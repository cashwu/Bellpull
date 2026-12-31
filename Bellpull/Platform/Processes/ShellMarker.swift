/// Lets a shell config skip slow sections when Bellpull is the caller.
enum ShellMarker {
    /// `TINYCAST` stays: a config written before the rename would silently stop matching without it.
    static let environment = ["BELLPULL": "1", "TINYCAST": "1"]
}
