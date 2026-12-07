import AppKit

/// Vim's `:e` in the editor. `:e path` opens a Markdown file or a folder in the main window, like the `sumi`
/// command: a Markdown file that does not exist yet is created. `:e` alone reads the shown file again.
/// What cannot be opened is said at the bottom of the editor, like Vim's error line, with a beep.
@MainActor
enum VimEdit {
    static func run(_ argument: String, in app: AppState) {
        let argument = argument.trimmingCharacters(in: .whitespaces)
        if argument.isEmpty {
            guard app.store.fileURL != nil else { return fail(L("Not editing a file: give a path, as in :e notes.md"), in: app) }
            app.store.reloadFile()
            return
        }
        // A relative path starts at the shown file's folder; in a note, at the home folder.
        let base = app.store.documentDir?.path ?? NSHomeDirectory()
        let url: URL
        switch PathResolver.resolve(argument, cwd: base) {
        case .file(let found), .folder(let found):
            url = found
        case .create(let new):
            let descriptor = open(new.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
            if descriptor >= 0 {
                close(descriptor)
            } else if errno != EEXIST {
                return fail(String(format: L("Cannot create %@"), argument), in: app)
            }
            url = new
        case .missing:
            return fail(String(format: L("No such file or folder: %@"), argument), in: app)
        case .notMarkdown:
            return fail(String(format: L("Not a Markdown file: %@ (Sumi opens .md, .markdown and .mdown)"), argument), in: app)
        case .unsupported:
            return fail(String(format: L("Cannot open %@: not a file or folder"), argument), in: app)
        }
        FileOpener.shared.open([url], focusEditor: true)
    }

    private static func fail(_ message: String, in app: AppState) {
        NSSound.beep()
        app.editor.call("vimMessage", ["text": message, "error": true])
    }
}
