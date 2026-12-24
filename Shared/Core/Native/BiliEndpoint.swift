import Foundation

/// One Bilibili endpoint, as extracted from the Go core's registry.
struct BiliEndpoint: Sendable {
    let name: String
    let url: String
    let base: String
    let path: String
    let sign: String
}

/// The base URLs the endpoint registry refers to.
enum BiliBase {
    static let urls: [String: String] = [
        "www": "https://www.bilibili.com",
        "api": "https://api.bilibili.com",
        "vc": "https://api.vc.bilibili.com",
        "app": "https://app.bilibili.com",
        "live": "https://api.live.bilibili.com",
        "live-trace": "https://live-trace.bilibili.com",
        "live-web": "https://live.bilibili.com",
        "passport": "https://passport.bilibili.com",
        "message": "https://message.bilibili.com",
        "dynamic-share": "https://t.bilibili.com",
        "opus": "https://www.bilibili.com/opus",
        "space": "https://space.bilibili.com",
        "account": "https://account.bilibili.com",
        "mall": "https://mall.bilibili.com",
        "sponsor-block": "https://www.bsbsb.top",
    ]

    static func url(for base: String) -> String {
        urls[base] ?? urls["api"]!
    }
}

/// The constant values the Bilibili clients share.
enum BiliConstants {
    /// Desktop browser User-Agent for the web endpoint family.
    static let userAgentWeb = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
    /// The app User-Agent. Never pair it with a web Referer: that combination
    /// trips Bilibili's risk control (-352).
    static let userAgentApp = "Mozilla/5.0 BiliDroid/8.43.0 (bbcallen@gmail.com) os/android model/android mobi_app/android build/8430300 channel/master innerVer/8430300 osVer/15 network/2"

    static let webOrigin = "https://www.bilibili.com"
    static let webReferer = "https://www.bilibili.com/"
    static let liveOrigin = "https://live.bilibili.com"
    static let liveReferer = "https://live.bilibili.com/"

    /// The WBI permutation table.
    static let mixinKeyTable: [Int] = [
        46, 47, 18, 2, 53, 8, 23, 32, 15, 50, 10, 31, 58, 3, 45, 35, 27, 43, 5, 49,
        33, 9, 42, 19, 29, 28, 14, 39, 12, 38, 41, 13,
    ]

    static let navPath = "/x/web-interface/nav"

    static let statisticsApp = "{\"appId\":1,\"platform\":3,\"version\":\"8.43.0\",\"abtest\":\"\"}"

    static let dynamicFeatures = "itemOpusStyle,listOnlyfans,onlyfansQaCard"
    static let dynamicDetailFeatures = "itemOpusStyle,opusBigCover,onlyfansVote,endFooterHidden,decorationCard,onlyfansAssetsV2,ugcDelete,onlyfansQaCard,editable,opusPrivateVisible,avatarAutoTheme,sunflowerStyle,cardsEnhance,eva3CardOpus,eva3CardVideo,eva3CardComment,eva3CardVote,eva3CardUser"
    static let opusDetailFeatures = "itemOpusStyle,opusBigCover,onlyfansVote,endFooterHidden,decorationCard,onlyfansAssetsV2,ugcDelete,onlyfansQaCard,editable,opusPrivateVisible,avatarAutoTheme,sunflowerStyle,cardsEnhance,eva3CardOpus,eva3CardVideo,eva3CardComment,eva3CardVote,eva3CardUser"
}

/// Which header family a request belongs to.
///
/// The User-Agent, Origin and Referer have to stay in one family: the app
/// User-Agent together with a web Referer is exactly what makes Bilibili's
/// risk control answer -352.
enum BiliHeaderFamily: String {
    case app
    case web
    case live
    case other

    static func forBase(_ base: String) -> BiliHeaderFamily {
        switch base {
        case "app", "passport":
            return .app
        case "live", "live-trace", "live-web":
            return .live
        case "api", "www", "vc", "space", "account", "opus", "dynamic-share", "mall", "message":
            return .web
        default:
            return .other
        }
    }
}
