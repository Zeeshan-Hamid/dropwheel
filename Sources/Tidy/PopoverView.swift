import SwiftUI
import TidyCore

struct PopoverView: View {
    @Bindable var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State var selected: Bucket?
    @State var pull = 0.0

    private let palette = Palette()

    private var groups: [(bucket: Bucket, moves: [PlannedMove])] {
        Bucket.allCases.compactMap { bucket in
            let moves = model.plan.filter { $0.category == bucket }
            return moves.isEmpty ? nil : (bucket, moves)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.horizontal, 20).padding(.top, 18)
            tabs.padding(.horizontal, 20).padding(.top, 12)
            Cabinet(counts: groups.map(\.moves.count), open: groups.firstIndex { $0.bucket == selected }, pull: pull, palette: palette)
                .frame(height: groups.isEmpty ? 150 : 220)
                .padding(.horizontal, 20).padding(.vertical, 6)
            content.padding(.horizontal, 20)
            footer.padding(20)
        }
        .frame(width: 360)
        .foregroundStyle(palette.ink)
        .background(palette.paper)
        .environment(\.colorScheme, .dark)
        .onChange(of: model.plan, initial: true) {
            if selected == nil || !groups.contains(where: { $0.bucket == selected }) {
                // Open the fullest drawer so the first look already says something.
                select(groups.max { $0.moves.count < $1.moves.count }?.bucket)
            }
        }
    }

    private func select(_ bucket: Bucket?) {
        guard bucket != selected else { return }
        selected = bucket
        if reduceMotion { pull = 1; return }
        pull = 0
        DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.22)) { pull = 1 } }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.folder.lastPathComponent.uppercased()).font(.hud(30, .heavy)).italic().lineLimit(1)
                    Text((model.folder.path as NSString).abbreviatingWithTildeInPath)
                        .font(.system(size: 11)).foregroundStyle(palette.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                if !model.inPlace {
                    Text("\(model.plan.count)").font(.hud(38, .heavy)).monospacedDigit()
                        .accessibilityLabel("\(model.plan.count) loose items")
                }
                Button { model.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.plain).foregroundStyle(palette.secondary).padding(.bottom, 8)
                    .help("Rescan the front Finder folder").accessibilityLabel("Rescan")
            }
            palette.sunset.frame(height: 3)
            if let hint = model.hint {
                Text(hint).font(.system(size: 11)).foregroundStyle(palette.secondary)
            }
        }
    }

    private var tabs: some View {
        HStack(spacing: 3) {
            ForEach([false, true], id: \.self) { inPlace in
                let on = model.inPlace == inPlace
                Button { model.inPlace = inPlace } label: {
                    Text(inPlace ? "SORT IN PLACE" : "INTO FOLDERS")
                        .font(.hud(14, .heavy)).tracking(1)
                        .foregroundStyle(on ? palette.paper : palette.secondary)
                        .frame(maxWidth: .infinity).frame(height: 28)
                        .background(on ? Color.white : palette.raised)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .scanning: message("Reading the folder…", "Checking for projects and duplicate files.")
        case .refused(let reason): message("This folder stays as it is", reason)
        case .done(let text): banner(text)
        case .ready where model.inPlace:
            message("Sort without moving anything", "Finder groups this folder by kind, then name. No file is renamed or moved.")
        case .ready where model.plan.isEmpty: message("Nothing to move", "This folder is already organized.")
        case .ready:
            VStack(spacing: 0) {
                ForEach(groups, id: \.bucket) { group in row(group.bucket, group.moves) }
            }
        }
    }

    private func row(_ bucket: Bucket, _ moves: [PlannedMove]) -> some View {
        let on = selected == bucket
        return VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(palette.hairline).frame(height: 1)
            Button { select(bucket) } label: {
                HStack(spacing: 10) {
                    Rectangle().fill(on ? palette.accent : .clear).frame(width: 3, height: 14)
                    Text(bucket.title.uppercased()).font(.hud(15, on ? .heavy : .semibold)).tracking(0.8)
                    Spacer()
                    Text("×\(moves.count)").font(.hud(16, .heavy)).monospacedDigit().foregroundStyle(on ? palette.ink : palette.secondary)
                }
                .frame(height: 27)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(bucket.title), \(moves.count) items")
            if on {
                let names = moves.prefix(3).map(\.source.lastPathComponent).joined(separator: ", ")
                Text(moves.count > 3 ? "\(names) and \(moves.count - 3) more" : names)
                    .font(.system(size: 11)).foregroundStyle(palette.secondary)
                    .lineLimit(2).truncationMode(.middle)
                    .padding(.leading, 13).padding(.bottom, 7)
            }
        }
    }

    private func banner(_ text: String) -> some View {
        let undone = text.hasPrefix("Restored"), failed = text.contains("Couldn't") || text.contains("didn't")
        return VStack(spacing: 2) {
            Text(failed ? "NOT DONE" : undone ? "REWOUND" : model.inPlace ? "SORTED" : "FOLDER CLEARED")
                .font(.hud(38, .heavy)).italic().foregroundStyle(palette.sunset)
            Text(text).font(.hud(15, .semibold)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(LinearGradient(colors: [.clear, palette.raised, .clear], startPoint: .top, endPoint: .bottom))
    }

    private func message(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased()).font(.hud(22, .heavy)).tracking(0.8)
            Text(detail).font(.system(size: 12)).foregroundStyle(palette.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var footer: some View {
        let ready = model.inPlace ? model.phase == .ready : !model.plan.isEmpty
        let title = model.inPlace ? "Sort by kind" : model.plan.isEmpty ? "Organize" : "Organize \(model.plan.count) item\(model.plan.count == 1 ? "" : "s")"
        return VStack(spacing: 12) {
            Button { model.organize() } label: {
                Text(title.uppercased())
                    .font(.hud(20, .heavy)).italic().tracking(1.5)
                    .foregroundStyle(ready ? palette.onAccent : palette.secondary)
                    .frame(maxWidth: .infinity).frame(height: 40)
                    .background(ready ? AnyShapeStyle(palette.sunset) : AnyShapeStyle(palette.raised), in: Slant())
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .disabled(!ready)

            if model.runs > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    Rectangle().fill(palette.hairline).frame(height: 1)
                    HStack {
                        Text("Tidied \(model.runs) time\(model.runs == 1 ? "" : "s")" + (model.lastRun.map { ", last \($0.formatted(date: .abbreviated, time: .shortened))" } ?? ""))
                            .foregroundStyle(palette.secondary)
                        Spacer()
                        Button("Log") { model.showLog() }.buttonStyle(.plain).foregroundStyle(palette.secondary)
                    }
                    HStack(spacing: 16) {
                        Button("Undo last") { model.undo() }
                        Button("Restore original") { model.undo(all: true) }
                    }
                    .buttonStyle(.plain).fontWeight(.semibold)
                }
                .font(.system(size: 12))
            }

            HStack {
                Spacer()
                Text("⌥⌘O").accessibilityLabel("Shortcut: Option Command O")
                Button("Quit") { NSApp.terminate(nil) }.padding(.leading, 12)
            }
            .buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(palette.secondary)
        }
    }
}

struct Slant: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.addLines([CGPoint(x: r.minX + 10, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                    CGPoint(x: r.maxX - 10, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
        p.closeSubpath()
        return p
    }
}
