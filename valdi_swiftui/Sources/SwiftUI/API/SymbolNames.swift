import Foundation

/// What a screen reader calls a symbol that nobody gave a name, such as the one in a button without a text: what it stands for,
/// not what it is called in code. A symbol that is not here is read by its parts.
enum SymbolNames {
    private static let known: [String: (english: String, chinese: String)] = [
        "plus": ("Add", "添加"), "minus": ("Remove", "减少"), "xmark": ("Close", "关闭"), "checkmark": ("Done", "完成"),
        "ellipsis": ("More", "更多"), "trash": ("Delete", "删除"), "magnifyingglass": ("Search", "搜索"),
        "chevron.left": ("Back", "返回"), "chevron.backward": ("Back", "返回"), "chevron.right": ("Forward", "前进"), "chevron.forward": ("Forward", "前进"),
        "chevron.up": ("Up", "向上"), "chevron.down": ("Down", "向下"),
        "arrow.up": ("Up", "向上"), "arrow.down": ("Down", "向下"), "arrow.left": ("Left", "向左"), "arrow.right": ("Right", "向右"),
        "arrow.uturn.backward": ("Undo", "撤销"), "arrow.uturn.forward": ("Redo", "重做"), "arrow.clockwise": ("Refresh", "刷新"),
        "square.and.arrow.up": ("Share", "共享"), "square.and.arrow.down": ("Save", "存储"), "doc.on.doc": ("Copy", "拷贝"),
        "slider.horizontal.3": ("Adjust", "调整"), "house": ("Home", "主页"), "star": ("Favorite", "收藏"), "heart": ("Love", "喜爱"),
        "play": ("Play", "播放"), "pause": ("Pause", "暂停"), "stop": ("Stop", "停止"), "eye": ("Show", "显示"),
        "lock": ("Locked", "已锁定"), "lock.open": ("Unlocked", "已解锁"), "info": ("Info", "信息"), "questionmark": ("Help", "帮助"),
        "person": ("Person", "联系人"), "person.2": ("People", "联系人"), "bell": ("Notifications", "通知"), "bookmark": ("Bookmark", "书签"), "calendar": ("Calendar", "日历"),
        "camera": ("Camera", "相机"), "photo": ("Photo", "照片"), "video": ("Video", "视频"), "link": ("Link", "链接"), "paperclip": ("Attachment", "附件"),
        "pencil": ("Edit", "编辑"), "square.and.pencil": ("Compose", "撰写"), "gear": ("Settings", "设置"), "gearshape": ("Settings", "设置"), "flag": ("Flag", "旗标"), "tag": ("Tag", "标签"),
        "phone": ("Call", "电话"), "phone.down": ("Hang Up", "挂断"), "message": ("Message", "信息"), "envelope": ("Mail", "邮件"), "cart": ("Cart", "购物车"), "bag": ("Bag", "购物袋"),
        "backward": ("Rewind", "倒带"), "forward": ("Fast Forward", "快进"), "backward.end": ("Previous", "上一个"), "forward.end": ("Next", "下一个"), "shuffle": ("Shuffle", "随机播放"), "repeat": ("Repeat", "重复"),
        "speaker.wave.2": ("Volume", "音量"), "speaker.slash": ("Muted", "静音"), "mic": ("Microphone", "麦克风"), "line.3.horizontal.decrease": ("Filter", "过滤"), "map": ("Map", "地图"), "location": ("Location", "位置"),
        "power": ("Power", "电源"), "timer": ("Timer", "计时器"), "folder": ("Folder", "文件夹"), "printer": ("Print", "打印"), "exclamationmark.triangle": ("Warning", "警告"), "list.bullet": ("List", "列表"),
    ]

    static func name(of symbol: String, in locale: Locale) -> String {
        // In a circle or filled, it means the same.
        var base = symbol[...]
        while let end = [".fill", ".circle", ".square", ".rectangle"].first(where: { base.hasSuffix($0) }), known[String(base)] == nil { base = base.dropLast(end.count) }
        guard let name = known[String(base)] else { return symbol.replacingOccurrences(of: ".", with: " ") }
        return locale.identifier.hasPrefix("zh") ? name.chinese : name.english
    }
}
