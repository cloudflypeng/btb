package bili

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

// Config wires the client into the process.
type Config struct {
	// CacheDir stores the daily WBI mixin key.
	CacheDir string
	// Timeout is the OUTER cap for a whole request including retries
	// (default 30s).
	Timeout time.Duration
	// RequestTimeout is the per-attempt timeout for one upstream call
	// (default 10s).
	RequestTimeout time.Duration
	// OnCookies receives Set-Cookie values from every response. mid is 0 for
	// the anonymous jar.
	OnCookies func(mid int64, cookies []*http.Cookie)
	// Anon returns the current anonymous credential (buvid cookies).
	Anon func() *Credential
	// Logger receives debug output (stderr).
	Logger *slog.Logger
	// Debug logs every request URL and response code.
	Debug bool
}

// Client is the Bilibili HTTP transport shared by all RPC methods.
type Client struct {
	cfg  Config
	http *http.Client
	log  *slog.Logger
	wbi  *wbiCache

	// requestTimeout is the per-attempt timeout.
	requestTimeout time.Duration
	// bootOnce guards the one-time bootstrap (buvid + WBI key prefetch).
	bootOnce sync.Once
	// bootStarted is set as soon as the bootstrap starts.
	bootStarted atomic.Bool
	// bootDone is closed when the bootstrap finished (successfully or not).
	bootDone chan struct{}
	// bootErr holds the bootstrap error, if any.
	bootErr error
}

// NewClient builds a client. Transport keeps default proxy/HTTP2 behavior.
func NewClient(cfg Config) *Client {
	timeout := cfg.Timeout
	if timeout <= 0 {
		timeout = defaultHTTPTimeout
	}
	requestTimeout := cfg.RequestTimeout
	if requestTimeout <= 0 {
		requestTimeout = defaultRequestTimeout
	}
	logger := cfg.Logger
	if logger == nil {
		logger = slog.New(slog.NewTextHandler(os.Stderr, &slog.HandlerOptions{Level: slog.LevelInfo}))
	}
	return &Client{
		cfg:            cfg,
		log:            logger,
		http:           &http.Client{Timeout: timeout},
		wbi:            &wbiCache{path: filepath.Join(cfg.CacheDir, "wbi.json"), log: logger},
		requestTimeout: requestTimeout,
		bootDone:       make(chan struct{}),
	}
}

// AnonCredential returns the anonymous credential, creating an empty one when
// no provider is configured.
func (c *Client) AnonCredential() *Credential {
	if c.cfg.Anon != nil {
		if cred := c.cfg.Anon(); cred != nil {
			return cred
		}
	}
	return AnonymousCredential()
}

// Prepare runs the one-time bootstrap: the anonymous buvid cookies and the
// WBI signing key. It is safe to call it from several goroutines (only one
// bootstrap runs) and safe to call it more than once.
//
// The bootstrap NEVER sends a request without a signing key: if the WBI key
// cannot be obtained the affected requests fail with a clear retryable error
// instead of being sent unsigned.
func (c *Client) Prepare(ctx context.Context) error {
	c.bootStarted.Store(true)
	c.bootOnce.Do(func() {
		defer close(c.bootDone)
		if err := c.EnsureBuvid(ctx); err != nil {
			c.bootErr = err
			if c.log != nil {
				c.log.Warn("buvid bootstrap failed; using a local buvid", "error", err)
			}
		}
		if err := c.wbi.prefetch(ctx, c); err != nil {
			if c.log != nil {
				c.log.Warn("wbi key prefetch failed; signed requests will retry later", "error", err)
			}
		}
	})
	return c.bootErr
}

// waitReady blocks until the bootstrap finished or the cap expires. It never
// blocks forever: the first request may proceed without buvid after
// buvidWaitCap so a slow network cannot hang the app.
func (c *Client) waitReady(ctx context.Context) {
	if !c.bootStarted.Load() {
		// No bootstrap was requested: nothing to wait for.
		return
	}
	select {
	case <-c.bootDone:
		return
	default:
	}
	timer := time.NewTimer(buvidWaitCap)
	defer timer.Stop()
	select {
	case <-c.bootDone:
	case <-ctx.Done():
	case <-timer.C:
		if c.log != nil {
			c.log.Warn("buvid bootstrap still running; continuing without it", "cap", buvidWaitCap.String())
		}
	}
}

// EnsureBuvid bootstraps buvid3/buvid4/b_nut cookies on the anonymous jar if
// they are missing. Safe to call repeatedly.
func (c *Client) EnsureBuvid(ctx context.Context) error {
	anon := c.AnonCredential()
	if anon.Cookie("buvid3") != "" {
		return nil
	}
	result, err := c.Do(ctx, Spec{
		Base:       BaseAPI,
		Method:     http.MethodGet,
		Path:       AnonymousBuvidEndpoint,
		Sign:       SignNone,
		Credential: anon,
		skipReady:  true,
	})
	if err != nil {
		// Fall back to a locally generated buvid so requests still carry one.
		c.applyFallbackBuvid()
		return fmt.Errorf("buvid bootstrap: %w", err)
	}
	data, _ := result.JSON.(map[string]any)
	payload, _ := data["data"].(map[string]any)
	b3 := stringField(payload, "b_3")
	b4 := stringField(payload, "b_4")
	if b3 == "" {
		// Fall back to a locally generated buvid so requests still work.
		b3 = localBuvid()
	}
	cookies := map[string]string{
		"buvid3": b3,
		"b_nut":  fmt.Sprintf("%d", time.Now().Unix()),
	}
	if b4 != "" {
		cookies["buvid4"] = b4
	}
	c.applyCookies(c.anonMid(), cookies)
	return nil
}

// localBuvid generates a syntactically valid buvid3 value.
func localBuvid() string {
	b3 := "XY" + strings.ToUpper(fmt.Sprintf("%x", time.Now().UnixNano()))
	if len(b3) < 35 {
		b3 = (b3 + "0000000000000000000000000000000000")[:35]
	}
	return b3
}

// applyFallbackBuvid installs a locally generated buvid3 so the first
// requests are not sent without any buvid at all.
func (c *Client) applyFallbackBuvid() {
	c.applyCookies(c.anonMid(), map[string]string{
		"buvid3": localBuvid(),
		"b_nut":  fmt.Sprintf("%d", time.Now().Unix()),
	})
}

// mergeAnonCookies fills missing buvid-related cookies on a credential.
func (c *Client) mergeAnonCookies(cred *Credential) *Credential {
	if cred == nil {
		return c.AnonCredential()
	}
	if !cred.LoggedIn {
		return cred.WithFallbackCookies(nil)
	}
	return cred.WithFallbackCookies(c.AnonCredential().Cookies)
}

func (c *Client) anonMid() int64 { return 0 }

// applyCookies hands new cookie values to the persistence callback. A nil
// cookie value means deletion.
func (c *Client) applyCookies(mid int64, values map[string]string) {
	if c.cfg.OnCookies == nil || len(values) == 0 {
		return
	}
	now := time.Now()
	cookies := make([]*http.Cookie, 0, len(values))
	for k, v := range values {
		cookie := &http.Cookie{Name: k, Value: v, Path: "/", Domain: ".bilibili.com"}
		if v == "" {
			cookie.MaxAge = -1
			cookie.Expires = now.Add(-time.Hour)
		}
		cookies = append(cookies, cookie)
	}
	c.cfg.OnCookies(mid, cookies)
}

func stringField(m map[string]any, key string) string {
	if m == nil {
		return ""
	}
	switch v := m[key].(type) {
	case string:
		return v
	case json.Number:
		return v.String()
	case float64:
		return fmt.Sprintf("%v", v)
	}
	return ""
}

func numberField(m map[string]any, key string) int64 {
	if m == nil {
		return 0
	}
	switch v := m[key].(type) {
	case json.Number:
		n, _ := v.Int64()
		return n
	case float64:
		return int64(v)
	case int64:
		return v
	case string:
		var n int64
		fmt.Sscan(v, &n)
		return n
	}
	return 0
}

// wbiCache holds the daily WBI mixin key.
//
// The key is fetched at most once per day and concurrent first-time users
// share ONE fetch: the mutex is only held for the in-memory bookkeeping, never
// across the network call.
type wbiCache struct {
	mu    sync.Mutex
	mixin string
	day   string
	path  string
	log   *slog.Logger
	// inflight is the shared fetch that is currently running, if any.
	inflight *wbiFlight
}

// wbiFlight is one shared fetch of the mixin key.
type wbiFlight struct {
	done  chan struct{}
	mixin string
	err   error
}

type wbiFile struct {
	Day   string `json:"day"`
	Mixin string `json:"mixin"`
}

// key returns the current mixin key, fetching it if needed. When the key
// cannot be obtained the caller gets a retryable error; the caller MUST NOT
// continue with an unsigned request.
func (w *wbiCache) key(ctx context.Context, c *Client) (string, error) {
	for {
		w.mu.Lock()
		if mixin, ok := w.cachedLocked(); ok {
			w.mu.Unlock()
			return mixin, nil
		}
		if w.inflight != nil {
			flight := w.inflight
			w.mu.Unlock()
			select {
			case <-flight.done:
				if flight.err != nil {
					return "", flight.err
				}
				if mixin, ok := w.cached(); ok {
					return mixin, nil
				}
				// The shared fetch finished but the key is not cached (it
				// expired between the two calls); try again.
				continue
			case <-ctx.Done():
				return "", fmt.Errorf("wbi signing key unavailable: %w", ctx.Err())
			}
		}
		flight := &wbiFlight{done: make(chan struct{})}
		w.inflight = flight
		w.mu.Unlock()

		mixin, err := w.fetchAndStore(ctx, c)

		w.mu.Lock()
		w.inflight = nil
		w.mu.Unlock()
		flight.mixin, flight.err = mixin, err
		close(flight.done)

		if err != nil {
			return "", err
		}
		return mixin, nil
	}
}

// prefetch warms the key at startup so the first signed request does not have
// to wait for the network.
func (w *wbiCache) prefetch(ctx context.Context, c *Client) error {
	_, err := w.key(ctx, c)
	return err
}

// cached returns the in-memory key when it is still valid for today.
func (w *wbiCache) cached() (string, bool) {
	w.mu.Lock()
	defer w.mu.Unlock()
	return w.cachedLocked()
}

func (w *wbiCache) cachedLocked() (string, bool) {
	today := time.Now().Format("2006-01-02")
	if w.mixin != "" && w.day == today {
		return w.mixin, true
	}
	return "", false
}

// fetchAndStore loads the key from the on-disk cache or from the network.
func (w *wbiCache) fetchAndStore(ctx context.Context, c *Client) (string, error) {
	today := time.Now().Format("2006-01-02")
	w.mu.Lock()
	path := w.path
	w.mu.Unlock()
	if path != "" {
		if raw, err := os.ReadFile(path); err == nil {
			var f wbiFile
			if json.Unmarshal(raw, &f) == nil && f.Day == today && f.Mixin != "" {
				w.mu.Lock()
				w.mixin, w.day = f.Mixin, f.Day
				w.mu.Unlock()
				return f.Mixin, nil
			}
		}
	}
	mixin, err := w.fetch(ctx, c)
	if err != nil {
		return "", err
	}
	w.mu.Lock()
	w.mixin, w.day = mixin, today
	w.mu.Unlock()
	if path != "" {
		if raw, err := json.Marshal(wbiFile{Day: today, Mixin: mixin}); err == nil {
			_ = os.MkdirAll(filepath.Dir(path), 0o755)
			_ = os.WriteFile(path, raw, 0o600)
		}
	}
	return mixin, nil
}

func (w *wbiCache) fetch(ctx context.Context, c *Client) (string, error) {
	anon := c.AnonCredential()
	result, err := c.Do(ctx, Spec{
		Base:       BaseAPI,
		Method:     http.MethodGet,
		Path:       NavEndpoint,
		Sign:       SignNone,
		Credential: anon,
		skipReady:  true,
	})
	if err != nil {
		return "", fmt.Errorf("wbi signing key unavailable (retryable): %w", err)
	}
	root, _ := result.JSON.(map[string]any)
	data, _ := root["data"].(map[string]any)
	wbiImg, _ := data["wbi_img"].(map[string]any)
	imgURL := stringField(wbiImg, "img_url")
	subURL := stringField(wbiImg, "sub_url")
	if imgURL == "" || subURL == "" {
		return "", fmt.Errorf("wbi signing key unavailable (retryable): nav response missing wbi_img (code=%v message=%v)", root["code"], root["message"])
	}
	mixin := mixinKey(fileBase(imgURL) + fileBase(subURL))
	if mixin == "" {
		return "", fmt.Errorf("wbi signing key unavailable (retryable): invalid wbi keys: %s %s", imgURL, subURL)
	}
	return mixin, nil
}

// fileBase returns the base name without extension, mirroring Utils.getFileName.
func fileBase(raw string) string {
	name := raw
	if i := strings.LastIndexAny(name, "/\\"); i >= 0 {
		name = name[i+1:]
	}
	for _, suffix := range []string{"?x-oss-process=image/resize,w_100", "?x-oss-process=image/resize,m_fill,w_100", "?x-oss-process=image/resize,w_100/format,png"} {
		name = strings.TrimSuffix(name, suffix)
	}
	if i := strings.LastIndex(name, "?"); i >= 0 {
		name = name[:i]
	}
	if i := strings.LastIndex(name, "."); i >= 0 {
		name = name[:i]
	}
	return name
}
