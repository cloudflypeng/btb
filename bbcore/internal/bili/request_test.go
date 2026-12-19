package bili

import (
	"context"
	"fmt"
	"io"
	"net/http"
	"strings"
	"sync/atomic"
	"testing"
)

// roundTripFunc turns a function into an http.RoundTripper.
type roundTripFunc func(*http.Request) (*http.Response, error)

func (f roundTripFunc) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

func jsonResponse(status int, body string) *http.Response {
	return &http.Response{
		StatusCode: status,
		Header:     http.Header{"Content-Type": []string{"application/json"}},
		Body:       io.NopCloser(strings.NewReader(body)),
	}
}

func newTestClient(t *testing.T, rt http.RoundTripper) *Client {
	t.Helper()
	c := NewClient(Config{CacheDir: t.TempDir()})
	c.http = &http.Client{Transport: rt}
	return c
}

func TestHeaderFamilyAppHasNoReferer(t *testing.T) {
	var got *http.Request
	c := newTestClient(t, roundTripFunc(func(r *http.Request) (*http.Response, error) {
		got = r
		return jsonResponse(200, `{"code":0,"data":{}}`), nil
	}))
	if _, err := c.Do(context.Background(), Spec{Base: BaseApp, Path: "/x/v2/feed/index"}); err != nil {
		t.Fatalf("Do: %v", err)
	}
	if !strings.Contains(got.Header.Get("User-Agent"), "BiliDroid") {
		t.Errorf("app family User-Agent = %q", got.Header.Get("User-Agent"))
	}
	if ref := got.Header.Get("Referer"); ref != "" {
		t.Errorf("app family must not send a Referer, got %q", ref)
	}
	if org := got.Header.Get("Origin"); org != "" {
		t.Errorf("app family must not send an Origin, got %q", org)
	}
}

func TestHeaderFamilyWebSendsDesktopHeaders(t *testing.T) {
	var got *http.Request
	c := newTestClient(t, roundTripFunc(func(r *http.Request) (*http.Response, error) {
		got = r
		return jsonResponse(200, `{"code":0,"data":{}}`), nil
	}))
	if _, err := c.Do(context.Background(), Spec{Base: BaseAPI, Path: "/x/web-interface/view"}); err != nil {
		t.Fatalf("Do: %v", err)
	}
	if ua := got.Header.Get("User-Agent"); !strings.Contains(ua, "Chrome") {
		t.Errorf("web family User-Agent = %q, want a desktop UA", ua)
	}
	if org := got.Header.Get("Origin"); org != "https://www.bilibili.com" {
		t.Errorf("web family Origin = %q", org)
	}
	if ref := got.Header.Get("Referer"); ref != "https://www.bilibili.com/" {
		t.Errorf("web family Referer = %q", ref)
	}
}

func TestExplicitHeadersWin(t *testing.T) {
	var got *http.Request
	c := newTestClient(t, roundTripFunc(func(r *http.Request) (*http.Response, error) {
		got = r
		return jsonResponse(200, `{"code":0,"data":{}}`), nil
	}))
	_, err := c.Do(context.Background(), Spec{
		Base: BaseAPI,
		Path: "/x/web-interface/search/type",
		Headers: map[string]string{
			"origin":  "https://search.bilibili.com",
			"referer": "https://search.bilibili.com/video?keyword=x",
		},
	})
	if err != nil {
		t.Fatalf("Do: %v", err)
	}
	if org := got.Header.Get("Origin"); org != "https://search.bilibili.com" {
		t.Errorf("Origin = %q, want the per-endpoint value", org)
	}
	if ref := got.Header.Get("Referer"); ref != "https://search.bilibili.com/video?keyword=x" {
		t.Errorf("Referer = %q, want the per-endpoint value", ref)
	}
}

func TestExplicitAppUserAgentSuppressesWebReferer(t *testing.T) {
	var got *http.Request
	c := newTestClient(t, roundTripFunc(func(r *http.Request) (*http.Response, error) {
		got = r
		return jsonResponse(200, `{"code":0,"data":{}}`), nil
	}))
	_, err := c.Do(context.Background(), Spec{
		Base:    BaseAPI,
		Path:    "/x/player/wbi/playurl",
		Headers: map[string]string{"User-Agent": UserAgentApp},
	})
	if err != nil {
		t.Fatalf("Do: %v", err)
	}
	if ref := got.Header.Get("Referer"); ref != "" {
		t.Errorf("app UA must not be paired with a web Referer, got %q", ref)
	}
}

func TestGetIsRetriedOn5xx(t *testing.T) {
	var calls int32
	c := newTestClient(t, roundTripFunc(func(r *http.Request) (*http.Response, error) {
		if atomic.AddInt32(&calls, 1) < 3 {
			return jsonResponse(500, `{"code":-500,"message":"oops"}`), nil
		}
		return jsonResponse(200, `{"code":0,"data":{"ok":true}}`), nil
	}))
	res, err := c.Do(context.Background(), Spec{Base: BaseAPI, Path: "/x/web-interface/view"})
	if err != nil {
		t.Fatalf("Do: %v", err)
	}
	if res.BiliCode() != 0 {
		t.Errorf("code = %d", res.BiliCode())
	}
	if got := atomic.LoadInt32(&calls); got != 3 {
		t.Errorf("calls = %d, want 3", got)
	}
}

func TestGetIsRetriedOnRiskControl(t *testing.T) {
	var calls int32
	c := newTestClient(t, roundTripFunc(func(r *http.Request) (*http.Response, error) {
		if atomic.AddInt32(&calls, 1) == 1 {
			return jsonResponse(200, `{"code":-352,"message":"risk control"}`), nil
		}
		return jsonResponse(200, `{"code":0,"data":{}}`), nil
	}))
	res, err := c.Do(context.Background(), Spec{Base: BaseAPI, Path: "/x/web-interface/ranking/v2"})
	if err != nil {
		t.Fatalf("Do: %v", err)
	}
	if res.BiliCode() != 0 {
		t.Errorf("code = %d", res.BiliCode())
	}
	if got := atomic.LoadInt32(&calls); got != 2 {
		t.Errorf("calls = %d, want 2", got)
	}
}

func TestPostIsNeverRetried(t *testing.T) {
	var calls int32
	c := newTestClient(t, roundTripFunc(func(r *http.Request) (*http.Response, error) {
		atomic.AddInt32(&calls, 1)
		return jsonResponse(500, `{"code":-500}`), nil
	}))
	if _, err := c.Do(context.Background(), Spec{
		Base:   BaseAPI,
		Path:   "/x/v2/dm/thumbup/add",
		Method: http.MethodPost,
	}); err != nil {
		t.Fatalf("Do: %v", err)
	}
	if got := atomic.LoadInt32(&calls); got != 1 {
		t.Errorf("calls = %d, want 1 (writes must not be retried)", got)
	}
}

func TestWbiFailureDoesNotSendUnsignedRequest(t *testing.T) {
	var calls int32
	c := newTestClient(t, roundTripFunc(func(r *http.Request) (*http.Response, error) {
		atomic.AddInt32(&calls, 1)
		if strings.Contains(r.URL.Path, "nav") {
			// A nav response without wbi_img: the key cannot be obtained.
			return jsonResponse(200, `{"code":0,"data":{}}`), nil
		}
		return jsonResponse(200, `{"code":0,"data":{}}`), nil
	}))
	_, err := c.Do(context.Background(), Spec{
		Base:   BaseAPI,
		Path:   "/x/web-interface/view",
		Sign:   SignWBI,
		Method: http.MethodGet,
	})
	if err == nil {
		t.Fatal("expected an error when the WBI key is unavailable")
	}
	if !strings.Contains(err.Error(), "wbi") {
		t.Errorf("error = %v, want a WBI specific error", err)
	}
	if got := atomic.LoadInt32(&calls); got != 1 {
		t.Errorf("calls = %d, want 1 (only the key fetch, no unsigned request)", got)
	}
}

func TestRedactURLHidesAccessKey(t *testing.T) {
	got := redactPath("https://api.bilibili.com/x/v2/view?access_key=secret&foo=bar")
	if strings.Contains(got, "secret") {
		t.Errorf("redacted URL still contains the token: %s", got)
	}
	if !strings.Contains(got, "foo=bar") {
		t.Errorf("redacted URL lost harmless parameters: %s", got)
	}
	_ = fmt.Sprint(got)
}
