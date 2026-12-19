package bili

import (
	"net/http"
	"net/url"
	"strings"
)

// Header families.
//
// # WHY THIS IS PER FAMILY AND NOT GLOBAL
//
// Measured on 2026-12-19 (7 endpoints x 3 header sets x 8 requests each):
// sending the *app* User-Agent together with a *web* Referer/Origin makes
// Bilibili's risk control answer -352 on /x/web-interface/ranking/v2 (7 of 8
// requests). A single global Referer therefore breaks the app endpoints, and
// a single global app UA breaks the web endpoints. The two families have to
// be kept apart:
//
//   - APP family (app.bilibili.com, passport.bilibili.com): the BiliDroid
//     User-Agent, the app-key header and NO Referer/Origin at all.
//   - WEB family (api.bilibili.com and the other web hosts): a desktop
//     browser User-Agent plus Origin/Referer of https://www.bilibili.com.
//   - LIVE family (live.bilibili.com and friends): desktop User-Agent plus
//     the live.bilibili.com Origin/Referer.
//
// Endpoints that need a specific Origin/Referer (search uses
// search.bilibili.com, live uses the room URL, playback uses a plain
// bilibili.com Referer) set them through Spec.Headers, which is applied LAST
// and therefore always wins over the family defaults. Do not "fix" this by
// adding a global Referer in applyHeaders: that is exactly what triggers -352.
const (
	headerFamilyApp   = "app"
	headerFamilyWeb   = "web"
	headerFamilyLive  = "live"
	headerFamilyOther = "other"
)

// headerFamilyFor maps a Spec.Base to the header family it belongs to.
func headerFamilyFor(base string) string {
	switch base {
	case BaseApp, BasePassport:
		// App endpoints and the app login endpoints stay on the app UA with
		// no Referer.
		return headerFamilyApp
	case BaseLive, BaseLiveTrace, BaseLiveWeb:
		return headerFamilyLive
	case BaseAPI, BaseWWW, BaseVC, BaseSpace, BaseAccount, BaseOpus,
		BaseDynamicShare, BaseMall, BaseMessage:
		return headerFamilyWeb
	default:
		// Unknown/external hosts (e.g. the sponsor-block list) get the desktop
		// UA but no bilibili Origin/Referer.
		return headerFamilyOther
	}
}

// headerValue looks up a header in the per-endpoint header map, ignoring the
// case of the key.
func headerValue(headers map[string]string, key string) string {
	if len(headers) == 0 {
		return ""
	}
	for k, v := range headers {
		if strings.EqualFold(k, key) {
			return v
		}
	}
	return ""
}

// effectiveFamily picks the family for one request. An explicitly provided
// User-Agent wins over the base: a request that carries the app UA is treated
// as an APP request (no web Referer), because the app UA combined with a web
// Referer is exactly what trips risk control (-352).
func effectiveFamily(spec Spec) string {
	ua := headerValue(spec.Headers, "User-Agent")
	if ua == "" {
		return headerFamilyFor(spec.Base)
	}
	if strings.Contains(ua, "BiliDroid") {
		return headerFamilyApp
	}
	return headerFamilyWeb
}

// applyFamilyHeaders sets the User-Agent and the Origin/Referer of the
// endpoint family. A header the caller set explicitly is never overwritten.
func applyFamilyHeaders(req *http.Request, spec Spec) {
	family := effectiveFamily(spec)
	if headerValue(spec.Headers, "User-Agent") == "" {
		if family == headerFamilyApp {
			req.Header.Set("User-Agent", UserAgent)
		} else {
			req.Header.Set("User-Agent", UserAgentWeb)
		}
	}
	switch family {
	case headerFamilyApp:
		// No Referer/Origin for the app family on purpose (see above).
		return
	case headerFamilyLive:
		if headerValue(spec.Headers, "Origin") == "" {
			req.Header.Set("Origin", LiveOrigin)
		}
		if headerValue(spec.Headers, "Referer") == "" {
			req.Header.Set("Referer", LiveReferer)
		}
	case headerFamilyOther:
		// Nothing but the User-Agent.
	default:
		if headerValue(spec.Headers, "Origin") == "" {
			req.Header.Set("Origin", WebOrigin)
		}
		if headerValue(spec.Headers, "Referer") == "" {
			req.Header.Set("Referer", WebReferer)
		}
	}
}

// sensitiveQueryKeys are redacted from logged URLs so tokens never reach the
// device log.
var sensitiveQueryKeys = map[string]bool{
	"access_key":    true,
	"token":         true,
	"csrf":          true,
	"sessdata":      true,
	"bili_jct":      true,
	"password":      true,
	"buvid":         true,
	"buvid3":        true,
	"buvid4":        true,
	"refresh_token": true,
}

// redactURL renders a URL for logging: query parameters that may carry a
// credential are replaced by "***".
func redactURL(u *url.URL) string {
	if u == nil {
		return ""
	}
	clone := *u
	q := clone.Query()
	changed := false
	for key := range q {
		if sensitiveQueryKeys[strings.ToLower(key)] {
			q.Set(key, "***")
			changed = true
		}
	}
	if changed {
		clone.RawQuery = encodeQuery(q)
	}
	return clone.String()
}

// redactPath hides credentials embedded in a path or in an absolute URL.
func redactPath(path string) string {
	if path == "" {
		return ""
	}
	if u, err := url.Parse(path); err == nil && u.Host != "" {
		return redactURL(u)
	}
	if len(path) > 160 {
		return path[:160] + "..."
	}
	return path
}

// endpointLabel returns a short label for logs.
func endpointLabel(spec Spec) string {
	if spec.Name != "" {
		return spec.Name
	}
	return redactPath(spec.Path)
}
