import SwiftUI

extension PerchModule {
    static func focus(_ timer: FocusTimer, todos: TodoStore) -> PerchModule {
        PerchModule(id: "focus", title: "Focus", symbol: "checklist", size: CGSize(width: 540, height: 216)) {
            AnyView(FocusView(timer: timer, todos: todos))
        }
    }
}

private struct FocusView: View {
    let timer: FocusTimer
    let todos: TodoStore

    var body: some View {
        HStack(spacing: 16) {
            timerColumn.frame(width: 172)
            todoColumn
        }
        .padding(.top, 10)
    }

    // MARK: Timer

    private var timerColumn: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                VStack(spacing: 6) { lengthButton(-5); lengthButton(-1) }
                dial
                VStack(spacing: 6) { lengthButton(5); lengthButton(1) }
            }
            HStack(spacing: 6) {
                control("arrow.counterclockwise", "Reset") { timer.reset() }.disabled(timer.isUntouched)
                control(timer.isRunning ? "pause.fill" : "play.fill", timer.isRunning ? "Pause" : "Start") { timer.toggle() }
                control("forward.end.fill", timer.phase == .focus ? "Skip to break" : "Skip to focus") { timer.skip() }
            }
        }
        .animation(.smooth(duration: 0.3), value: timer.phase)
        .animation(.smooth(duration: 0.25), value: timer.canAdjustLength)
    }

    private var dial: some View {
        // Only ticks while the timer runs.
        TimelineView(.animation(minimumInterval: 1, paused: !timer.isRunning)) { _ in
            let remaining = timer.remaining()
            let seconds = Int(remaining.rounded(.up))
            ZStack {
                Circle().stroke(.white.opacity(0.14), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: timer.progress())
                    .stroke(timer.phase.tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(timer.isRunning ? .linear(duration: 1) : .smooth(duration: 0.35), value: seconds)
                VStack(spacing: 0) {
                    Text(FocusTimer.text(remaining))
                        .font(.system(size: 23, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(seconds)))
                        .animation(.smooth(duration: 0.3), value: seconds)
                    Text(timer.phase.title)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .contentTransition(.opacity)
                }
            }
        }
        .frame(width: 96, height: 96)
    }

    /// Fades out once a phase has started, since its length can't change halfway through.
    private func lengthButton(_ change: Int) -> some View {
        let count = abs(change)
        let title = "\(count) \(count == 1 ? "minute" : "minutes") \(change > 0 ? "longer" : "shorter")"
        return Button { timer.adjustLength(by: change) } label: {
            Text(change > 0 ? "+\(count)" : "−\(count)")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .frame(width: 28, height: 24)
                .background(.white.opacity(0.13), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.pressable)
        .buttonRepeatBehavior(.enabled)
        .disabled(!timer.canAdjustLength(by: change))
        .opacity(timer.canAdjustLength ? 1 : 0)
        .help(title)
        .accessibilityLabel(title)
    }

    private func control(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 38, height: 28)
                .background(.white.opacity(0.13), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.pressable)
        .help(title)
        .accessibilityLabel(title)
    }

    // MARK: To-dos

    private var todoColumn: some View {
        VStack(spacing: 6) {
            TextField("", text: Binding(get: { todos.draft }, set: { todos.draft = $0 }))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .onSubmit { todos.addDraft() }
                .accessibilityLabel("Add a task")
                .background(alignment: .leading) {
                    // The built-in placeholder is as bright as typed text here.
                    if todos.draft.isEmpty {
                        Text("Add a task").font(.system(size: 13)).foregroundStyle(.white.opacity(0.5)).accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(.white.opacity(0.13), in: .capsule)
            if todos.items.isEmpty {
                Text("Nothing to do")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(todos.items) {
                            TodoRow(todo: $0, todos: todos)
                                .transition(.opacity.combined(with: .scale(scale: 0.95)))
                        }
                    }
                }
                .scrollIndicators(.never)
                HStack {
                    Text("\(todos.openCount) left").foregroundStyle(.secondary)
                    Spacer()
                    if todos.openCount < todos.items.count {
                        Button("Clear done") { todos.removeDone() }.buttonStyle(.quiet)
                    }
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 12)
            }
        }
        .animation(.smooth(duration: 0.25), value: todos.items)
    }
}

private struct TodoRow: View {
    let todo: Todo
    let todos: TodoStore
    // Spelled out because the @State macro plugin only ships with full Xcode, not the Command Line Tools.
    private let isHovered = State(initialValue: false)

    init(todo: Todo, todos: TodoStore) {
        self.todo = todo
        self.todos = todos
    }

    var body: some View {
        HStack(spacing: 8) {
            Button { todos.toggle(todo.id) } label: {
                HStack(spacing: 8) {
                    Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(todo.isDone ? .green : .secondary)
                    Text(todo.title)
                        .strikethrough(todo.isDone)
                        .foregroundStyle(todo.isDone ? .secondary : .primary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.pressable)
            .accessibilityValue(todo.isDone ? "Done" : "Not done")
            if isHovered.wrappedValue {
                Button { todos.remove(todo.id) } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel("Delete \(todo.title)")
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 12)
        .frame(height: 26)
        .background(.white.opacity(isHovered.wrappedValue ? 0.08 : 0), in: .rect(cornerRadius: 8))
        .animation(.easeOut(duration: 0.15), value: isHovered.wrappedValue)
        .onHover { isHovered.wrappedValue = $0 }
        .help(todo.title)
    }
}

extension FocusTimer.Phase {
    var tint: Color { self == .focus ? .orange : .green }
}

/// Shown on both sides of the closed notch while the timer runs.
struct FocusLiveView: View {
    static let sideWidth: CGFloat = 54

    let timer: FocusTimer
    let notchWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: timer.phase.symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: Self.sideWidth)
            Color.clear.frame(width: notchWidth)
            TimelineView(.animation(minimumInterval: 1, paused: !timer.isRunning)) { _ in
                Text(FocusTimer.text(timer.remaining()))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: Self.sideWidth)
        }
        .foregroundStyle(timer.phase.tint)
    }
}
