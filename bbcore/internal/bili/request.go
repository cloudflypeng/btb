package bili

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"math/rand"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/andybalholm/brotli"
)

// Signature modes used by Spec.Sign / endpoint defaults.
const (
	SignNone = "none"
	SignWBI  = "wbi"
	SignApp  = "app"
)

// Spec describes one outgoing request.
type Spec struct {
	// Base selects the base URL when Path is not absolute.
	Base string
	// Method defaults to GET.
	Method string
	// Path is a path ("/x/...") or an absolute URL.
	Path string
	// Name is an optional endpoint name used for logging.
	Name string
	// Query is merged into the URL query. It is also what WBI signs.
	Query url.Values
	// Form is sent as application/x-www-form-urlencoded when set.
	Form url.Values
	// JSON is sent as an application/json body when set (and Form is nil).
	JSON any
	// Body is sent verbatim when set (takes precedence over Form/JSON).
	Body []byte
	// ContentType overrides the inferred content type.
	ContentType string
	// Sign is one of SignNone, SignWBI, SignApp. Empty means none.
	Sign string
	// Headers override generated headers.
	Headers map[string]string
	// Credential is the account snapshot for cookies/access_key. Nil means
	// anonymous.
	Credential *Credential
	// NoCookies suppresses the Cookie header.
	NoCookies bool
	// SkipAccessKey omits access_key from app-signed requests.
	SkipAccessKey bool

	// skipReady bypasses the "wait for the buvid bootstrap" gate. It is used
	// by the bootstrap itself to avoid a deadlock.
	skipReady bool
}

// Result is a completed upstream response.
type Result struct {
	Status      int         `json:"status"`
	Header      http.Header `json:"-"`
	JSON        any         `json:"-"`
	Body        []byte      `json:"-"`
	ContentType string      `json:"content_type,omitempty"`
	FinalURL    string      `json:"-"`
}

// Do executes a request and returns the decoded response.
//
// Idempotent GET requests are retried on network errors, HTTP 412, HTTP 5xx
// and the Bilibili risk-control codes -352/-403. Write requests (POST) are
// never retried.
func (c *Client) Do(ctx context.Context, spec Spec) (*Result, error) {
	if spec.Method == "" {
		spec.Method = http.MethodGet
	}
	spec.Method = strings.ToUpper(spec.Method)

	if !spec.skipReady {
		// The first request waits for the buvid bootstrap (capped, so it can
		// never hang forever).
		c.waitReady(ctx)
	}

	cred := spec.Credential
	if cred == nil {
		cred = c.AnonCredential()
	}
	cred = c.mergeAnonCookies(cred)

	if err := c.applySigning(ctx, &spec, cred); err != nil {
		return nil, err
	}

	attempts := 1
	if isIdempotent(spec.Method) {
		attempts = maxRetries + 1
	}

	var lastErr error
	for attempt := 0; attempt < attempts; attempt++ {
		if attempt > 0 {
			if err := sleepBackoff(ctx, attempt); err != nil {
				return nil, err
			}
		}
		res, err := c.doOnce(ctx, spec, cred)
		if err != nil {
			lastErr = err
			if ctx.Err() != nil {
				return nil, err
			}
			if attempt < attempts-1 {
				c.logRetry(spec, err, attempt+1)
				continue
			}
			return nil, err
		}
		if attempt < attempts-1 && retryableResult(res) {
			c.logRetry(spec, fmt.Errorf("http %d code %d", res.Status, res.BiliCode()), attempt+1)
			continue
		}
		if attempt > 0 && retryableResult(res) {
			if c.log != nil {
				c.log.Warn("bili request still failing after retries",
					"endpoint", endpointLabel(spec), "status", res.Status, "code", res.BiliCode())
			}
		}
		return res, nil
	}
	if lastErr != nil {
		return nil, lastErr
	}
	return nil, fmt.Errorf("request failed: %s", redactPath(spec.Path))
}

// isIdempotent reports whether a method may be retried. Only GET is retried;
// every write (POST/PUT/DELETE) is sent exactly once.
func isIdempotent(method string) bool {
	return strings.ToUpper(method) == http.MethodGet
}

// retryableResult reports whether the response asks for a retry.
func retryableResult(res *Result) bool {
	if res == nil {
		return false
	}
	if res.Status == http.StatusPreconditionFailed || res.Status >= 500 {
		return true
	}
	switch res.BiliCode() {
	case -352, -403:
		// -352: risk control, -403: access denied by the anti-crawler.
		return true
	}
	return false
}

// sleepBackoff waits before the next attempt: exponential backoff with
// +/-50% jitter.
func sleepBackoff(ctx context.Context, attempt int) error {
	delay := retryBaseDelay << (attempt - 1)
	if delay > 2*time.Second {
		delay = 2 * time.Second
	}
	jitter := 0.5 + rand.Float64()
	wait := time.Duration(float64(delay) * jitter)
	timer := time.NewTimer(wait)
	defer timer.Stop()
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-timer.C:
		return nil
	}
}

// logRetry logs a retry decision. It never prints cookies or tokens.
func (c *Client) logRetry(spec Spec, err error, attempt int) {
	if c.log == nil {
		return
	}
	c.log.Warn("bili request retrying", "endpoint", endpointLabel(spec), "attempt", attempt, "error", err.Error())
}

// doOnce performs a single upstream attempt.
func (c *Client) doOnce(ctx context.Context, spec Spec, cred *Credential) (*Result, error) {
	target, err := buildURL(spec)
	if err != nil {
		return nil, err
	}

	var payload []byte
	contentType := spec.ContentType
	switch {
	case spec.Body != nil:
		payload = spec.Body
	case spec.Form != nil:
		payload = []byte(encodeQuery(spec.Form))
		if contentType == "" {
			contentType = "application/x-www-form-urlencoded"
		}
	case spec.JSON != nil:
		raw, err := json.Marshal(spec.JSON)
		if err != nil {
			return nil, fmt.Errorf("encode json body: %w", err)
		}
		payload = raw
		if contentType == "" {
			contentType = "application/json"
		}
	}

	// Per-attempt timeout; the outer cap lives on the http.Client.
	reqCtx, cancel := c.withRequestTimeout(ctx)
	defer cancel()

	var bodyReader io.Reader
	if payload != nil {
		bodyReader = bytes.NewReader(payload)
	}

	req, err := http.NewRequestWithContext(reqCtx, spec.Method, target.String(), bodyReader)
	if err != nil {
		return nil, err
	}

	applyHeaders(req, spec, cred, contentType)

	if c.cfg.Debug && c.log != nil {
		c.log.Debug("request", "method", spec.Method, "url", redactURL(target))
	}

	started := time.Now()
	resp, err := c.http.Do(req)
	if err != nil {
		return nil, fmt.Errorf("%s %s: %w", spec.Method, redactURL(target), err)
	}
	defer resp.Body.Close()

	var reader io.Reader = io.LimitReader(resp.Body, maxResponseBytes)
	if strings.Contains(strings.ToLower(resp.Header.Get("Content-Encoding")), "br") {
		reader = brotli.NewReader(reader)
	}
	raw, err := io.ReadAll(reader)
	if err != nil {
		return nil, fmt.Errorf("read response: %w", err)
	}
	elapsed := time.Since(started)

	if cookies := resp.Cookies(); len(cookies) > 0 && c.cfg.OnCookies != nil {
		c.cfg.OnCookies(cred.Mid, cookies)
	}

	result := &Result{
		Status:      resp.StatusCode,
		Header:      resp.Header,
		Body:        raw,
		ContentType: resp.Header.Get("Content-Type"),
	}
	if resp.Request != nil && resp.Request.URL != nil {
		result.FinalURL = resp.Request.URL.String()
	}
	if decoded, ok := decodeJSON(raw); ok {
		result.JSON = decoded
	}

	c.logTiming(spec, target, elapsed, result)
	return result, nil
}

// withRequestTimeout derives the per-attempt context. The shorter of the
// caller's deadline and the configured request timeout wins.
func (c *Client) withRequestTimeout(ctx context.Context) (context.Context, context.CancelFunc) {
	timeout := c.requestTimeout
	if timeout <= 0 {
		timeout = defaultRequestTimeout
	}
	if deadline, ok := ctx.Deadline(); ok {
		if remaining := time.Until(deadline); remaining < timeout {
			timeout = remaining
			if timeout <= 0 {
				timeout = time.Millisecond
			}
		}
	}
	return context.WithTimeout(ctx, timeout)
}

// logTiming writes one line per request so P50/P95 per endpoint can be
// computed from the device log. Cookies and tokens are never printed.
func (c *Client) logTiming(spec Spec, target *url.URL, elapsed time.Duration, res *Result) {
	if c.log == nil {
		return
	}
	code := int64(0)
	status := 0
	if res != nil {
		status = res.Status
		code = res.BiliCode()
	}
	c.log.Info("bili request",
		"endpoint", endpointLabel(spec),
		"method", spec.Method,
		"url", redactURL(target),
		"elapsed_ms", elapsed.Milliseconds(),
		"status", status,
		"code", code,
	)
}

func (c *Client) applySigning(ctx context.Context, spec *Spec, cred *Credential) error {
	switch spec.Sign {
	case SignApp:
		carrier := spec.Form
		if carrier == nil {
			if spec.Query == nil {
				spec.Query = url.Values{}
			}
			carrier = spec.Query
		}
		if cred.LoggedIn && cred.AccessKey != "" && !spec.SkipAccessKey {
			carrier.Set("access_key", cred.AccessKey)
		}
		appSign(carrier)
	case SignWBI:
		if spec.Query == nil {
			spec.Query = url.Values{}
		}
		mixin, err := c.wbi.key(ctx, c)
		if err != nil {
			// There is NO unsigned fallback: sending an unsigned request
			// invites risk control (-352/-403) and hides the failure.
			return fmt.Errorf("wbi signing failed, request not sent: %w", err)
		}
		wbiSign(spec.Query, mixin)
	}
	if spec.Form != nil && spec.Method == http.MethodPost &&
		cred.LoggedIn && cred.CSRF() != "" && !spec.Form.Has("csrf") &&
		spec.Base != BaseApp && spec.Base != BasePassport {
		spec.Form.Set("csrf", cred.CSRF())
	}
	return nil
}

func buildURL(spec Spec) (*url.URL, error) {
	raw := spec.Path
	if !strings.HasPrefix(raw, "http://") && !strings.HasPrefix(raw, "https://") {
		base := baseURLs[spec.Base]
		if base == "" {
			base = baseURLs[BaseAPI]
		}
		raw = strings.TrimRight(base, "/") + "/" + strings.TrimLeft(raw, "/")
	}
	u, err := url.Parse(raw)
	if err != nil {
		return nil, fmt.Errorf("invalid url %q: %w", raw, err)
	}
	merged := u.Query()
	for k, values := range spec.Query {
		for _, v := range values {
			merged.Add(k, v)
		}
	}
	u.RawQuery = encodeQuery(merged)
	return u, nil
}

func applyHeaders(req *http.Request, spec Spec, cred *Credential, contentType string) {
	// The User-Agent and the Origin/Referer are chosen PER FAMILY, never
	// globally: the app User-Agent paired with a web Referer triggers risk
	// control (-352). See headers.go for the measurements.
	applyFamilyHeaders(req, spec)
	req.Header.Set("env", "prod")
	req.Header.Set("app-key", appKeyHdr)
	req.Header.Set("x-bili-aurora-zone", auroraZone)
	if cred != nil && cred.LoggedIn {
		req.Header.Set("x-bili-mid", fmt.Sprintf("%d", cred.Mid))
		req.Header.Set("x-bili-aurora-eid", AuroraEID(cred.Mid))
	}
	if contentType != "" {
		req.Header.Set("Content-Type", contentType)
	}
	if !spec.NoCookies && spec.Base != BaseApp {
		if cookie := cred.CookieHeader(); cookie != "" {
			req.Header.Set("Cookie", cookie)
		}
	}
	// Per-endpoint headers are applied last and therefore win over the
	// family defaults (search, live and playback set their own Referer).
	for k, v := range spec.Headers {
		req.Header.Set(k, v)
	}
}

func decodeJSON(raw []byte) (any, bool) {
	trimmed := bytes.TrimSpace(raw)
	if len(trimmed) == 0 {
		return nil, false
	}
	if trimmed[0] != '{' && trimmed[0] != '[' {
		return nil, false
	}
	dec := json.NewDecoder(bytes.NewReader(trimmed))
	dec.UseNumber()
	var out any
	if err := dec.Decode(&out); err != nil {
		return nil, false
	}
	return out, true
}

// JSONMap returns the decoded body as an object (nil when not an object).
func (r *Result) JSONMap() map[string]any {
	if m, ok := r.JSON.(map[string]any); ok {
		return m
	}
	return nil
}

// BiliCode returns the upstream "code" field.
func (r *Result) BiliCode() int64 {
	return numberField(r.JSONMap(), "code")
}

// BiliMessage returns the upstream "message" field.
func (r *Result) BiliMessage() string {
	return stringField(r.JSONMap(), "message")
}
