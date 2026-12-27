import Foundation

/// Everything that lives as long as the app, shared by the tabs and the closed notch.
final class AppModel {
    let tray: TrayStore
    let timer: FocusTimer
    let todos: TodoStore
    let music: MusicPlayer
    let clipboard: ClipboardStore
    let notes: NotesStore
    let mirror: Mirror
    let mic = MicCheck()
    let levels: LevelsController
    let tabs: TabLayout

    init(tray: TrayStore = TrayStore(), timer: FocusTimer = FocusTimer(defaults: .standard), todos: TodoStore = TodoStore(),
         music: MusicPlayer = MusicPlayer(), clipboard: ClipboardStore = ClipboardStore(), notes: NotesStore = NotesStore(), mirror: Mirror = Mirror(),
         levels: LevelsController = LevelsController(), tabs: TabLayout = TabLayout()) {
        self.tray = tray
        self.timer = timer
        self.todos = todos
        self.music = music
        self.clipboard = clipboard
        self.notes = notes
        self.mirror = mirror
        self.levels = levels
        self.tabs = tabs
    }

    /// Every tab, in the standard order. `TabLayout` decides which are shown and where.
    private(set) lazy var modules: [PerchModule] = [
        .home(music), .system, .tray(tray), .focus(timer, todos: todos), .clipboard(clipboard), .notes(notes), .mirror(mirror, mic: mic),
    ]
}
