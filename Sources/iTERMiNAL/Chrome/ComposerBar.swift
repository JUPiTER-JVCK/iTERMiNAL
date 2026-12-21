import SwiftUI
import AppKit

/// A floating, self-contained terminal.
///
/// It owns its own shell rather than typing into whichever pane happens to
/// have focus, so nothing entered here can land in the window behind it — the
/// transcript below the input is that shell, not a copy of anything else.
///
/// It can be dragged anywhere in the content area and collapsed to a pill;
/// both survive relaunch.
struct ComposerBar: View {
    /// The surface this card floats over. Its offset is clamped against these
    /// bounds, so shrinking the window can never strand the card off-screen.
    let bounds: CGSize
    @Binding var frameInSurface: CGRect

    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    @State private var input = AssistantCommandDraft(text: "")
    @State private var assistantDraft: AssistantCommandDraft?
    @State private var assistantTarget: AssistantDraftTarget?
    @State private var comparison: AssistantCommandComparison?

    private struct AssistantDraftTarget: Equatable {
        let workspaceID: UUID?
        let sessionID: UUID?
        let target: ComposerTarget
    }

    private var text: String {
        get { input.text }
        nonmutating set {
            if input.text != newValue { input = AssistantCommandDraft(text: newValue) }
        }
    }
    @StateObject private var ai = ComposerAIController()
    /// Ghost text, history search and file completion for the input.
    @StateObject private var suggestions = ComposerSuggestions()
    /// Notices when a command run from here prints something that reads like
    /// an error, so Explain / Fix it can be offered.
    @StateObject private var outcome = CommandOutcomeWatcher()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showActions = false
    /// Live drag delta, folded into the persisted offset when the drag ends.
    @State private var dragDelta: CGSize = .zero
    /// Where arrow-key recall currently sits in the history, and the
    /// half-typed line it interrupted.
    @State private var historyIndex: Int?
    @State private var draft = ""
    /// The card's rendered size, measured so the drag clamp can keep the whole
    /// card on screen rather than guessing from the container alone.
    @State private var cardSize: CGSize = .zero
    /// Darkens the grip while a drag is in flight, so it is obvious the card
    /// has been picked up.
    @State private var dragging = false
    /// Whether the input has keyboard focus, reported by the editor.
    @State private var inputFocused = false
    /// What `CommandNotes` found in the line typed, a moment after typing stops.
    @State private var notes: [String] = []
    @State private var effects: CommandExplainer.EffectReview?
    @State private var reviewedLine = ""
    /// Whether the tray under the card is out, set by the arrow beside "+" and
    /// remembered across launches. Hidden until asked for: the card is the part
    /// that is always wanted.
    @AppStorage("composerTrayOpen") private var trayShown = false
    /// Whether the transcript above the input is folded away. The shell or chat
    /// behind it carries on; this only puts the view of it away, so the card
    /// can be as small as an input again without ending anything. Remembered
    /// across launches, like the tray.
    @AppStorage(ComposerStorage.transcriptRetracted) private var transcriptRetracted = false

    var body: some View {
        Group {
            if settings.composerCollapsed {
                collapsedPill
                    .transition(Motion.morphTransition(reduceMotion: reduceMotion))
            } else {
                expandedCard
                    .transition(Motion.morphTransition(reduceMotion: reduceMotion))
            }
        }
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: ComposerSizeKey.self, value: proxy.size)
            }
        )
        .onPreferenceChange(ComposerSizeKey.self) { size in
            guard size != cardSize else { return }
            cardSize = size
            clampToBounds()
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(ComposerCoverage.space))
        } action: { frame in
            frameInSurface = frame
        }
        .offset(
            x: settings.composerOffsetX + dragDelta.width,
            y: settings.composerOffsetY + dragDelta.height
        )
        .animation(Motion.morph, value: settings.composerCollapsed)
        .sheet(item: $comparison) { change in
            AssistantCommandComparisonSheet(
                change: change,
                canApply: canApply(change),
                apply: { apply(change) }
            )
        }
        .onChange(of: bounds) { _, _ in clampToBounds() }
        .onAppear {
            // Asked when it is needed rather than kept: a session's directory
            // changes under a card that is not being redrawn.
            suggestions.directory = { destinationDirectory }
            suggestions.start(
                composerHistory: store.composerHistory,
                readsShellHistory: settings.composerSuggestFromShellHistory
            )
            handlePendingHelp()
            handlePendingInsert()
        }
        .onChange(of: store.composerHistory) { _, history in suggestions.setComposerHistory(history) }
        .onChange(of: store.composerHelpRequest) { _, _ in handlePendingHelp() }
        .onChange(of: store.composerInsertRequest) { _, _ in handlePendingInsert() }
        .onChange(of: settings.composerSuggestFromShellHistory) { _, reads in suggestions.setReadsShellHistory(reads) }
        // A list that is open follows the text, including changes the editor
        // is not told about, such as the field being cleared on send. So does
        // the quick reference strip, which shows the flags of a command typed
        // here while the input has the keyboard: only the command reaches it,
        // and only once it is one the completion table knows.
        .onChange(of: text) { _, newText in
            suggestions.refresh(text: newText, caret: suggestions.caret)
            noteQuickReference(text: newText, focused: inputFocused)
        }
        .onChange(of: inputFocused) { _, focused in noteQuickReference(text: text, focused: focused) }
        .onChange(of: settings.composerTarget) { _, _ in noteQuickReference(text: text, focused: inputFocused) }
        // Notes about the line follow it a moment after typing stops. Keyed on
        // the setting too, so switching it off clears them at once, and
        // restarted by every change, so a line still being typed is never read.
        .task(id: commandToReview) { await refreshNotes() }
        // Hiding the composer mid-request used to leave the call running with
        // nothing left to show its answer.
        .onDisappear {
            ai.cancel()
            outcome.stop()
            suggestions.close()
            noteQuickReference(text: "", focused: false)
        }
    }

    /// Tells the quick reference strip what is typed here — only while this
    /// is a shell's input. Typed for the assistant, it is a message, and the
    /// flags of a command named in it are no use there.
    private func noteQuickReference(text: String, focused: Bool) {
        var chat = false
        if case .assistant = store.composerDestination { chat = true }
        QuickReferenceModel.shared.noteComposer(text: text, focused: focused && settings.showQuickReference && !chat)
    }

    /// How far the card may travel from home while staying fully on the
    /// surface, with a margin so it never sits flush against an edge.
    ///
    /// This used to guess from the container alone, which let a wide card hang
    /// off the side — the limits have to account for how big the card actually
    /// is. Home is horizontally centred and bottom-aligned, so the horizontal
    /// room is the slack either side and the vertical room is upward only.
    private var offsetLimits: (x: ClosedRange<Double>, y: ClosedRange<Double>) {
        let margin: Double = 12
        let horizontal = max(0, (bounds.width - cardSize.width) / 2 - margin)
        let vertical = max(0, bounds.height - cardSize.height - margin * 2)
        return (-horizontal...horizontal, -vertical...0)
    }

    /// Transcript height that still leaves room for the rest of the card.
    ///
    /// The stored preference is a wish, not a guarantee: the window can be as
    /// short as 560pt, and a transcript that tall would push the input and its
    /// controls off the bottom — leaving the composer visible but unusable.
    /// Everything above and below the transcript needs roughly this much.
    private var maxTranscriptHeight: Double {
        let chrome: Double = 170
        return max(100, bounds.height - chrome)
    }

    private var effectiveTranscriptHeight: Double {
        min(settings.composerTranscriptHeight, maxTranscriptHeight)
    }

    /// The card's fill, honouring the opacity and vibrancy settings.
    ///
    /// Vibrancy is expressed by letting the fill go translucent so the terminal
    /// shows through, rather than by adding an NSVisualEffectView: the card
    /// floats over app content, not over the desktop, so a material would
    /// sample the wrong thing.
    private func cardFill(_ theme: Theme) -> Color {
        let base = theme.floatingSurface
        let opacity = settings.composerVibrancy
            ? min(settings.composerOpacity, 0.85)
            : settings.composerOpacity
        return base.opacity(opacity)
    }

    /// Re-anchors the card when the window shrinks under it. Writes only on a
    /// real change — this runs on every frame of a live window resize.
    private func clampToBounds() {
        let limits = offsetLimits
        let x = settings.composerOffsetX.clamped(to: limits.x)
        let y = settings.composerOffsetY.clamped(to: limits.y)
        if x != settings.composerOffsetX { settings.composerOffsetX = x }
        if y != settings.composerOffsetY { settings.composerOffsetY = y }
    }

    // MARK: Collapsed

    /// The folded composer. It says where what is typed will go, shows when the
    /// AI is still working on a reply or a shell is still alive, opens with the
    /// caret already in the input, and — from its context menu — switches the
    /// destination without opening at all.
    private var collapsedPill: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        // Not a Button: a Button owns the press, so a drag that started on it
        // either did nothing or ended by opening the composer. A tap opens it
        // and a drag moves it, which a plain view with both gestures does.
        return HStack(spacing: 8) {
            Image(systemName: settings.composerTarget.icon)
                .font(.system(size: 10, weight: .semibold))
            Text(isChatting ? "Ask anything" : "Run anything")
                .font(.system(size: 12))
            ComposerPillStatus(
                chat: store.composerChat,
                shellAlive: store.composerHasRun,
                accent: settings.accentColor
            )
            Image(systemName: "chevron.up")
                .font(.system(size: 8, weight: .semibold))
                .opacity(0.6)
        }
        .foregroundStyle(theme.textSecondary)
        .padding(.horizontal, 14)
        .frame(height: 32)
        .elevated(cornerRadius: 16, radius: Elevation.composer.radius, y: Elevation.composer.y, fill: cardFill(theme), outsideOnly: true)
        .contentShape(Rectangle())
        .onTapGesture {
            // Not just un-collapsing: the point of opening it is to type.
            store.focusComposer()
        }
        .gesture(moveGesture)
        .onHover { inside in
            if inside { NSCursor.openHand.set() } else { NSCursor.arrow.set() }
        }
        .help("Show the composer (⇧⌘M) · drag to move")
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Show the composer")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { store.focusComposer() }
        .contextMenu {
            Picker("Run in", selection: $settings.composerTarget) {
                ForEach(ComposerTarget.allCases) { target in
                    Label(target.shortLabel, systemImage: target.icon).tag(target)
                }
            }
            .pickerStyle(.inline)
        }
    }

    // MARK: Expanded

    private var expandedCard: some View {
        cardStack
            .animation(reduceMotion ? nil : Motion.panel, value: trayShown)
            .animation(reduceMotion ? nil : Motion.panel, value: showsTranscript)
    }

    private var cardStack: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        return VStack(spacing: 8) {
            if let banner = ai.banner {
                // A dismiss (and, while a request is in flight, a stop) —
                // without one the banner sat above the input until the user
                // happened to run a non-`@ai` command, and a hung endpoint
                // left a spinner with nothing to cancel it.
                HStack(alignment: .top, spacing: 6) {
                    ComposerAIBannerView(banner: banner, theme: theme, actions: bannerActions)
                        // As tall as the button beside it, with a one-line
                        // banner in the middle of that height. The offer's
                        // capsule buttons already make its row about 20pt, and
                        // the dismiss button, a bare glyph pinned to the top of
                        // the row, sat a few points above the text it belongs to.
                        .frame(minHeight: 20, alignment: .leading)
                    Spacer(minLength: 0)
                    Button {
                        withAnimation(Motion.banner) {
                            ai.cancel()
                            ai.clearBanner()
                        }
                    } label: {
                        Image(systemName: banner == .thinking ? "stop.circle" : "xmark")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            // The card's own header buttons are 20pt boxes. This
                            // was a bare 11pt glyph, which was all there was to
                            // click.
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(banner == .thinking ? "Stop the request" : "Dismiss")
                }
                .transition(Motion.bannerTransition(reduceMotion: reduceMotion))
            }

            // One surface for the card and the tray under it, so there is one
            // outline, one fill and one shadow to line up. The tray used to be
            // a second shape tucked under the first, and where its square top
            // met the card's rounded bottom corners they left a gap.
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    gripBar(theme: theme)

                    if showsTranscript {
                        transcriptBlock(theme: theme)
                            .transition(Motion.bannerTransition(reduceMotion: reduceMotion))
                    }

                    if !visibleNotes.isEmpty || visibleEffects != nil {
                        VStack(alignment: .leading, spacing: 2) {
                            if let review = visibleEffects, !review.summary.isEmpty {
                                Text(review.summary)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(theme.textPrimary)
                                    .help((review.findings.map(\.reason) + [review.coverageReason].compactMap { $0 })
                                        .joined(separator: "\n"))
                                if let reason = review.coverageReason {
                                    Text(reason).font(.caption).foregroundStyle(theme.textSecondary)
                                }
                            }
                            ForEach(visibleNotes.prefix(3), id: \.self) { note in
                                Label(note, systemImage: "exclamationmark.triangle")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                        }
                        // The warning sign over the "+" below it. At 4 it sat 7pt
                        // short of it and 5pt in from the field's edge: on neither.
                        .padding(.leading, ComposerMetrics.glyphColumn)
                        .padding(.trailing, 4)
                        .accessibilityElement(children: .combine)
                        .transition(Motion.bannerTransition(reduceMotion: reduceMotion))
                    }

                    inputField(theme: theme)
                }
                // Less above than at the sides and below: the grip row is taller
                // than its 4pt capsule, which leaves the capsule with about the
                // same air above it as between it and the field.
                .padding(.horizontal, 12)
                .padding(.top, 4)
                // Less below while the tray is out: it supplies the rest.
                .padding(.bottom, trayShown ? 6 : 12)

                if trayShown {
                    ComposerStatusTray(theme: theme)
                        .transition(trayTransition)
                }
            }
            // A distinctly lighter surface and a deeper shadow, so this reads
            // as floating above the terminal rather than painted onto it. The
            // shadow is cast outside the card only: through a translucent fill
            // it showed as a dark smear that swelled over a dark background.
            .elevated(cornerRadius: 22, radius: Elevation.composerExpanded.radius, y: Elevation.composerExpanded.y, fill: cardFill(theme), outsideOnly: true)
        }
    }

    /// The tray fading in from just above where it settles. It does not slide
    /// from the card's edge: it is inside the card now, and sliding would pass
    /// over the input.
    private var trayTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -6))
    }

    /// Whether there is a transcript to show at all: the AI conversation, or
    /// the composer's own shell once it has run something — and only while the
    /// composer is pointed at it. Pointed at the terminals, its output is
    /// somewhere else, and a transcript of a shell nothing is typing into
    /// would just sit above the input.
    private var hasTranscript: Bool {
        isChatting || store.composerShellTranscriptVisible
    }

    /// Whether it is showing: there is one, and it has not been retracted.
    private var showsTranscript: Bool {
        hasTranscript && !transcriptRetracted
    }

    /// The transcript and the handle that resizes it, in one block so they
    /// fold away together.
    @ViewBuilder
    private func transcriptBlock(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if isChatting {
                // A chat instead of a shell: the same place, the same size,
                // and the same handle to resize it.
                ComposerChatView(
                    chat: store.composerChat,
                    modelName: settings.assistantModel.trimmingCharacters(in: .whitespacesAndNewlines),
                    theme: theme,
                    accent: settings.accentColor
                )
                .frame(height: effectiveTranscriptHeight)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(theme.surfaceBorder)
                )
            } else if let session = store.composerSession {
                // The composer's own shell. Identity is tied to the session so
                // a reset swaps the view rather than reusing a container still
                // hosting the old terminal.
                TerminalHostView(session: session, wantsKeyboardFocus: store.focusedSessionID == session.id)
                    .id(session.id)
                    .frame(height: effectiveTranscriptHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(theme.surfaceBorder)
                    )
            }

            TranscriptResizeHandle(
                height: $settings.composerTranscriptHeight,
                maxHeight: maxTranscriptHeight,
                theme: theme
            )
        }
    }

    /// Opens the transcript again, if it was retracted. Sending is the one
    /// moment the answer is wanted, so it never stays folded over a reply.
    private func revealTranscript() {
        guard transcriptRetracted else { return }
        withAnimation(reduceMotion ? nil : Motion.panel) { transcriptRetracted = false }
    }

    /// The card's drag handle: a grip in the middle, window controls on the
    /// right.
    ///
    /// Deliberately its own row rather than sharing one with the context
    /// chips. Those chips are menus, and with them in the handle the only
    /// actually grabbable part of it was the gaps between them.
    private func gripBar(theme: Theme) -> some View {
        HStack(spacing: 6) {
            Spacer(minLength: 0)

            Capsule()
                .fill(theme.textSecondary.opacity(dragging ? 0.5 : 0.28))
                .frame(width: 40, height: 4)

            Spacer(minLength: 0)
        }
        // Taller than it looks: the capsule is 4pt, but the grabbable strip
        // around it needs to be big enough to hit without aiming.
        .frame(height: 20)
        // Inset so the minimise button sits on the same vertical line as the
        // send button's centre at the card's other end.
        .overlay(alignment: .trailing) { headerControls(theme: theme).padding(.trailing, 8) }
        .contentShape(Rectangle())
        .onHover { NSCursor.openHand.set(); if !$0 { NSCursor.arrow.set() } }
        .gesture(moveGesture)
        // Double-click the handle to put it back where it started.
        .onTapGesture(count: 2) {
            withAnimation(Motion.panel) {
                settings.composerOffsetX = 0
                settings.composerOffsetY = 0
            }
        }
        .help("Drag to move the composer · double-click to reset")
    }

    /// Picks the card, or its pill, up and moves it.
    ///
    /// Measured in the window's own space, not the view's. The default is the
    /// view's local space, and this view is the thing being moved: each step
    /// shifts the space the next step is measured in, so the translation is
    /// measured against a target that has moved since — a feedback loop that
    /// showed as the card shuddering as it followed the pointer.
    private var moveGesture: some Gesture {
        // The default 10pt threshold swallowed short drags, which is what made
        // the card feel stuck — it only moved once you had committed to a big
        // gesture.
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                // Clamp while dragging, not only on release. Assigning the raw
                // translation let the card follow the pointer clean off the
                // surface and then snap back when let go, which is not what
                // "stays inside" should feel like.
                let limits = offsetLimits
                let x = (settings.composerOffsetX + value.translation.width)
                    .clamped(to: limits.x)
                let y = (settings.composerOffsetY + value.translation.height)
                    .clamped(to: limits.y)
                dragDelta = CGSize(
                    width: x - settings.composerOffsetX,
                    height: y - settings.composerOffsetY
                )
                if !dragging { dragging = true }
            }
            .onEnded { value in
                let limits = offsetLimits
                settings.composerOffsetX = (settings.composerOffsetX + value.translation.width)
                    .clamped(to: limits.x)
                settings.composerOffsetY = (settings.composerOffsetY + value.translation.height)
                    .clamped(to: limits.y)
                dragDelta = .zero
                dragging = false
            }
    }

    private func headerControls(theme: Theme) -> some View {
        HStack(spacing: 6) {
            if hasTranscript {
                Button {
                    withAnimation(reduceMotion ? nil : Motion.panel) {
                        transcriptRetracted.toggle()
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        // Points the way it will go: down to fold the
                        // transcript into the input, up to bring it back.
                        .rotationEffect(.degrees(transcriptRetracted ? 180 : 0))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(transcriptRetracted ? "Show the transcript" : "Retract the transcript")
                .accessibilityLabel(transcriptRetracted ? "Show transcript" : "Retract transcript")
            }

            if store.composerHasRun {
                Button {
                    store.resetComposerSession()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Restart this shell and clear the transcript")
            }

            Button {
                settings.composerCollapsed = true
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Minimise the composer")
        }
    }

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var commandToReview: String? {
        guard settings.composerShowNotes, !isChatting,
              !trimmedText.isEmpty, !trimmedText.lowercased().hasPrefix("@ai") else { return nil }
        return text
    }

    private var visibleNotes: [String] {
        guard let line = commandToReview, reviewedLine == line else { return [] }
        return notes
    }

    private var visibleEffects: CommandExplainer.EffectReview? {
        guard let line = commandToReview else { return nil }
        // The skipped state appears with the edit itself, before the debounce.
        if CommandNotes.exceedsLimit(line) { return CommandNotes.effects(for: line) }
        return line == reviewedLine ? effects : nil
    }

    private func refreshNotes() async {
        guard let line = commandToReview, !CommandNotes.exceedsLimit(line) else { return }
        try? await Task.sleep(nanoseconds: 400_000_000)
        guard !Task.isCancelled, commandToReview == line else { return }
        let updatedNotes = CommandNotes.notes(for: line)
        let updatedEffects = CommandNotes.effects(for: line)
        withAnimation(Motion.banner) {
            reviewedLine = line
            notes = updatedNotes
            effects = updatedEffects
        }
    }

    /// Whether what is typed here is a message to the AI model, not a command.
    private var isChatting: Bool {
        if case .assistant = store.composerDestination { return true }
        return false
    }

    private func send() {
        let command = trimmedText
        guard !command.isEmpty else { return }
        suggestions.close()
        if isChatting {
            // No shell, no `@ai` banner, no error watching: the message goes
            // into the conversation and the reply appears in it.
            ai.cancel()
            ai.clearBanner()
            outcome.stop()
            revealTranscript()
            store.composerChat.send(command, settings: settings, store: store)
            text = ""
            historyIndex = nil
            draft = ""
            return
        }
        if command.lowercased().hasPrefix("@ai") {
            // A bare `@ai` is a typo, not a prompt. Without this it reached
            // submit with an empty string and spent a real chat-completions
            // call on whatever the model made of the context alone.
            let prompt = ComposerAIController.stripAIPrefix(command)
            guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            outcome.stop()
            store.recordComposerCommand(command)
            store.logAssistantPrompt(prompt)
            text = ""
            historyIndex = nil
            draft = ""
            rememberAssistantDraft()
            withAnimation(Motion.banner) {
                ai.submit(prompt: prompt, store: store, settings: settings)
            }
            return
        }
        ai.cancel()
        ai.clearBanner()
        outcome.stop()
        // What the terminal shows before the command, so an error already on
        // screen is not taken for this command's. Only if an offer could be
        // made at all.
        let target = store.composerDestinationSession
        let workspaceID = store.assistantWorkspace(for: target?.id)?.id
        let watching = settings.assistantOfferErrorHelp && ai.assistantIsConfigured(workspaceID: workspaceID, store: store)
        let baseline = watching ? (target?.captureScrollback(maxBytes: CommandOutcomeWatcher.captureBytes) ?? "") : ""
        // The composer's own shell prints into the transcript, so a command
        // sent to it brings a retracted one back. Another terminal prints in
        // its own pane, and nothing here needs to open.
        if case .ownShell = store.composerDestination { revealTranscript() }
        // Wherever the tray under the card says: the focused terminal by
        // default, the composer's own shell if the user asked for that.
        withAnimation(Motion.panel) {
            store.sendFromComposer(command + "\n")
        }
        text = ""
        historyIndex = nil
        draft = ""
        if watching, let session = target ?? store.composerSession {
            outcome.start(session: session, command: command, baseline: baseline) { found in
                var offer = found
                offer.workspaceID = workspaceID
                withAnimation(Motion.banner) { ai.offer(offer) }
            }
        }
    }

    // MARK: Assistant

    /// What the banner's buttons do.
    private var bannerActions: ComposerAIBannerActions {
        ComposerAIBannerActions(
            insert: { reviewSuggestion($0) },
            help: { kind, offer in
                rememberAssistantDraft()
                withAnimation(Motion.banner) {
                    ai.requestHelp(kind, offer: offer, store: store, settings: settings)
                }
            },
            confirm: { request in
                withAnimation(Motion.banner) {
                    ai.confirm(request, store: store, settings: settings)
                }
            },
            decline: {
                withAnimation(Motion.banner) {
                    ai.cancel()
                    ai.clearBanner()
                }
            }
        )
    }

    private var draftTarget: AssistantDraftTarget {
        AssistantDraftTarget(
            workspaceID: store.currentWorkspace?.id, sessionID: store.composerDestinationSession?.id,
            target: settings.composerTarget
        )
    }

    private func rememberAssistantDraft() {
        assistantDraft = input
        assistantTarget = draftTarget
    }

    private func reviewSuggestion(_ command: String) {
        guard let assistantDraft else { return }
        comparison = AssistantCommandComparison(original: assistantDraft, proposed: command)
    }

    private func canApply(_ change: AssistantCommandComparison) -> Bool {
        assistantTarget == draftTarget && change.original == input && suggestions.apply != nil
    }

    private func apply(_ change: AssistantCommandComparison) {
        guard canApply(change), let replace = suggestions.apply else { return }
        historyIndex = nil
        draft = ""
        replace(ComposerSuggestions.Replacement(range: nil, text: change.proposed))
        comparison = nil
    }

    /// A request from the menu or the "+" menu to explain or fix what the
    /// composer's terminal last printed.
    /// A skill chosen elsewhere: its text goes into the input, after anything
    /// already typed. Not sent.
    private func handlePendingInsert() {
        guard let request = store.composerInsertPending else { return }
        store.composerInsertHandled = request.id
        historyIndex = nil
        text = Skill.insertion(request.text, into: text)
    }

    private func handlePendingHelp() {
        guard let request = store.composerHelpPending else { return }
        store.composerHelpHandled = request.id
        rememberAssistantDraft()
        withAnimation(Motion.banner) {
            ai.requestHelp(
                request.kind, offer: nil, selection: request.selection, originatingWorkspaceID: request.workspaceID,
                originatingSessionID: request.sessionID, store: store, settings: settings
            )
        }
    }

    // MARK: Input

    /// The command line, in a soft field that warms to the accent on focus,
    /// with the card's controls at its two ends.
    private func inputField(theme: Theme) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        // The controls sit inside the field, at its two ends, and stay on its
        // last line as the text grows: a row of their own under the field made
        // the card half as tall again for four small buttons.
        return HStack(alignment: .bottom, spacing: 2) {
            leadingControls(theme: theme)

            CommandInputView(
                text: Binding(get: { text }, set: { text = $0 }),
                placeholder: isChatting ? "Message the AI" : "Run anything",
                style: inputStyle(theme),
                workingDirectory: destinationDirectory,
                ghost: suggestions.ghost(for: text),
                ghostBase: text,
                suggestions: suggestions,
                focusPending: store.composerFocusPending,
                isFocused: $inputFocused,
                onFocusTaken: { store.composerFocusHandled = store.composerFocusRequest },
                onSubmit: send,
                onRecallEarlier: recallEarlier,
                onRecallLater: recallLater,
                autoClose: settings.composerAutoClose
            )

            trailingControls(theme: theme)
        }
        // Opaque and sRGB, so the colours chosen for it are checked against
        // exactly what is drawn. The focus change is the accent hairline.
        .background(shape.fill(Color(hex: Theme.inputFieldHex(for: colorScheme, themeID: appThemeID))))
        .overlay(
            shape.strokeBorder(
                inputFocused ? settings.accentColor.opacity(0.55) : theme.surfaceBorder,
                lineWidth: 1
            )
        )
        // With Reduce Motion on, the focus change is instant rather than eased.
        .animation(reduceMotion ? nil : Motion.field, value: inputFocused)
        // Above the field rather than in the card's layout, so opening it does
        // not move anything. Its bottom edge sits just over the field's top.
        .overlay(alignment: .topLeading) {
            SuggestionList(suggestions: suggestions, theme: theme, accent: settings.accentColor)
                .alignmentGuide(.top) { $0[.bottom] + 8 }
        }
        // Above what follows it in the card, or the row of controls below
        // would draw over the list's shadow.
        .zIndex(1)
    }

    /// "+" and the tray's arrow, at the field's leading end.
    private func leadingControls(theme: Theme) -> some View {
        HStack(spacing: 0) {
            // A popover rather than a Menu: the reference app groups
            // these under headings and gives each row a line of
            // explanation, neither of which a Menu can render.
            Button {
                showActions = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: ComposerMetrics.plusGlyphSize, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: ComposerMetrics.plusFrameWidth, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Recent commands, skills, transcript and assistant actions")
            .popover(isPresented: $showActions, arrowEdge: .top) {
                ComposerActionsPopover(
                    isPresented: $showActions,
                    typedCommand: text,
                    explainTyped: {
                        rememberAssistantDraft()
                        withAnimation(Motion.banner) {
                            ai.requestHelp(.explainCommand, offer: nil, typed: text, store: store, settings: settings)
                        }
                    }
                )
                .environmentObject(store)
                .environmentObject(settings)
                .focusRingOnlyByKeyboard()
            }

            // Shows and hides the tray under the card, which holds the
            // switch for where what is typed goes.
            Button {
                trayShown.toggle()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .rotationEffect(.degrees(trayShown ? 180 : 0))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 20, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(trayShown ? "Hide where commands run" : "Choose where commands run")
            .accessibilityLabel(trayShown ? "Hide destination tray" : "Show destination tray")
        }
        // 28pt tall and 3 up from the field's bottom edge: centred on a
        // single line of text, and on the last line of several.
        .padding(.leading, ComposerMetrics.controlInset)
        .padding(.bottom, 3)
    }

    /// Where input goes, and the send button, at the field's trailing end.
    private func trailingControls(theme: Theme) -> some View {
        HStack(spacing: 8) {
            SessionChip()

            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(trimmedText.isEmpty ? theme.textSecondary
                                     : Color(hex: PanelInk.ink(on: settings.resolvedAccentHex)))
                    .frame(width: 26, height: 26)
                    .background(
                        // The accent once there is something to send: the one
                        // control on the card that acts, in the app's colour.
                        Circle().fill(
                            trimmedText.isEmpty
                                ? theme.textSecondary.opacity(0.18)
                                : settings.accentColor
                        )
                    )
            }
            .buttonStyle(PressScaleButtonStyle())
            .disabled(trimmedText.isEmpty)
            .animation(reduceMotion ? nil : Motion.field, value: trimmedText.isEmpty)
            .help(isChatting ? "Send (Return)" : "Run (Return)")
            .accessibilityLabel(isChatting ? "Send" : "Run")
        }
        // Room between the text and the label. Only the text view's own inset
        // and the 2pt between the views stood there, about 5pt less than the
        // "+" end leaves before the first character, and the README's picture
        // shows a line just short of wrapping running to within 9pt of the
        // label.
        .padding(.leading, ComposerMetrics.trailingGap)
        .padding(.trailing, ComposerMetrics.controlInset)
        .padding(.bottom, 4)
    }

    /// The command colours for the field this is typed in, from the terminal
    /// theme where it reads and from a palette tuned for the field where it
    /// would not.
    private func inputStyle(_ theme: Theme) -> CommandInputStyle {
        let dark = colorScheme == .dark
        let terminal = settings.resolvedTerminalTheme(darkMode: dark)
        let colors = SyntaxPalette.colors(
            ansi: terminal.ansi,
            foreground: terminal.foreground,
            background: Theme.inputFieldHex(for: colorScheme, themeID: appThemeID),
            darkBackground: dark
        )
        return CommandInputStyle(
            colors: colors,
            body: NSColor(theme.textPrimary),
            accent: NSColor(settings.accentColor),
            placeholder: NSColor(theme.textSecondary)
        )
    }

    /// Where the command will run, for checking `./script` against and for
    /// completing file names in. Nil for a remote session, whose files this Mac
    /// cannot see.
    ///
    /// The composer's own shell, before it has started, begins where
    /// `composerShellDirectory` says — the same answer `ensureComposerSession`
    /// starts it with.
    private var destinationDirectory: String? {
        switch store.composerDestination {
        case .assistant:
            return nil
        case .terminal(let session):
            return session.isRemote ? nil : session.currentDirectory
        case .ownShell:
            return store.composerSession?.currentDirectory ?? store.composerShellDirectory
        }
    }

    // MARK: Arrow-key recall

    /// Walks back through commands this composer has run, the way a shell
    /// does. Multi-line input is left alone: there the arrows have to move
    /// the caret, and stealing them would make the field unusable.
    ///
    /// Both return whether they used the key; false hands it back to the text
    /// view, which moves the caret.
    private func recallEarlier() -> Bool {
        let history = store.composerHistory
        guard !text.contains("\n"), !history.isEmpty else { return false }
        if let historyIndex {
            guard historyIndex > 0 else { return true }
            self.historyIndex = historyIndex - 1
            text = history[historyIndex - 1]
        } else {
            // Remember the half-typed line so walking back down restores it.
            draft = text
            historyIndex = history.count - 1
            text = history[history.count - 1]
        }
        return true
    }

    private func recallLater() -> Bool {
        let history = store.composerHistory
        guard !text.contains("\n"), let historyIndex else { return false }
        if historyIndex + 1 < history.count {
            self.historyIndex = historyIndex + 1
            text = history[historyIndex + 1]
        } else {
            self.historyIndex = nil
            text = draft
        }
        return true
    }
}

/// The horizontal measurements inside the input field, in one place because
/// more than the field has to agree with them: the notes above it start on the
/// "+" glyph, and the label at its far end keeps a set distance from the text.
/// Retuning one here moves what depends on it, rather than leaving a number
/// somewhere else to drift out of line.
private enum ComposerMetrics {
    /// How far in from the field's edge the "+" sits at one end and the send
    /// button at the other, so the two ends are the same.
    static let controlInset: CGFloat = 5
    /// The "+" button's frame, and the size of the glyph centred in it.
    static let plusFrameWidth: CGFloat = 26
    static let plusGlyphSize: CGFloat = 14
    /// From the field's leading edge to the left of the "+" glyph: the inset,
    /// and the margin the frame leaves round the glyph, which this takes to be
    /// as wide as its point size. Close enough to put another icon over it.
    static var glyphColumn: CGFloat {
        controlInset + (plusFrameWidth - plusGlyphSize) / 2
    }
    /// Clear space between the text view and the label after it, over and above
    /// the text view's own 12pt inset and the 2pt between the views. Together
    /// they come to about what the "+" end leaves before the first character.
    static let trailingGap: CGFloat = 6
}

/// Gives a little under the pointer, so a button feels pressed rather than
/// merely clicked. Reduce Motion drops the movement.
struct PressScaleButtonStyle: ButtonStyle {
    /// How far the label gives. 0.97 rather than the 0.92 it had: beside the
    /// darkening it is as plain, and the glyph stays sharp at 1x (item 30).
    static let pressedScale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        PressScaleLabel(configuration: configuration)
    }

    /// A View, because only a View can read the environment.
    private struct PressScaleLabel: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @ObservedObject private var settings = AppSettings.shared

        var body: some View {
            PressedFace(pressed: configuration.isPressed, scale: reduceMotion ? 1 : PressScaleButtonStyle.pressedScale,
                        accent: settings.resolvedAccentHex) {
                configuration.label
            }
            .animation(reduceMotion ? nil : Motion.press, value: configuration.isPressed)
        }
    }

    /// Only the drawing gives, and its accent shifts away from the arrow's ink,
    /// so the arrow is never harder to see. The frame and the hit area are the
    /// ones the button has at rest.
    struct PressedFace<Label: View>: View {
        let pressed: Bool
        let scale: CGFloat
        let accent: UInt32
        @ViewBuilder let label: Label

        var body: some View {
            label
                .brightness(!pressed ? 0 : PanelInk.ink(on: accent) == 0xFFFFFF ? -0.12 : 0.12)
                .scaleEffect(pressed ? scale : 1)
                .contentShape(Rectangle())
        }
    }
}

/// A small badge on the folded pill: a spinner while the AI is working out a
/// reply, otherwise a dot while the composer's shell is still alive. Its own
/// view because only a view can watch the chat for the reply arriving.
private struct ComposerPillStatus: View {
    @ObservedObject var chat: ComposerChatModel
    let shellAlive: Bool
    let accent: Color

    var body: some View {
        if chat.isReplying {
            ProgressView()
                .controlSize(.mini)
                .frame(width: 10, height: 10)
                .help("The AI is replying")
        } else if shellAlive {
            // A quiet reminder that a shell is still alive down here.
            Circle()
                .fill(accent)
                .frame(width: 5, height: 5)
                .help("The composer's shell is running")
        }
    }
}

/// The strip along the bottom of the card when it is opened: where what is
/// typed goes — terminals, the composer's shell or the AI — and a line about
/// that place. Part of the card's own surface, set off by a hairline, and as
/// thin as the switch in it allows.
private struct ComposerStatusTray: View {
    let theme: Theme

    var body: some View {
        VStack(spacing: 0) {
            FadedDivider()
                .padding(.horizontal, 14)
            ComposerDestinationRow()
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(height: 30)
        }
        .padding(.bottom, 2)
    }
}
