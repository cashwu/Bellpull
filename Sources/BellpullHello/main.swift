import BellpullKit

try Hello.run(actionTitle: { $0.hasPrefix("zh") ? "打招呼" : "Greet" }) { locale, count in
    if locale.hasPrefix("zh") {
        return count == 0 ? "哈囉，世界！" : "哈囉，Bellpull！"
    }
    return count == 0 ? "Hello, World!" : "Hello, Bellpull!"
}
