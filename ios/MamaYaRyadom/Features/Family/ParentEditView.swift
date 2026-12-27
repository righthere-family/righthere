import SwiftUI

// MARK: - Parent Edit

struct ParentEditView: View {
    static let eveningOptions = ["19:00", "20:00", "21:00", "22:00"]

    let parentId: UUID?
    @State private var isShowingPaywall = false
    private let purchases = PurchaseModel.shared
    @Environment(\.dependencies) private var dependencies
    @Environment(\.dismiss) private var dismiss
    @State private var model = ParentEditViewModel()
    @State private var isConfirmingRemoval = false
    @State private var isConfirmingArchive = false
    @State private var scrollPosition = ScrollPosition()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if model.isWaiting {
                    inviteBlock
                        .padding(.bottom, 24)
                }

                FormUnderlineField(
                    label: L10n.formName(kind: model.kind),
                    placeholder: L10n.setupMomNamePlaceholder,
                    text: Bindable(model).name
                )

                if model.kind == .custom {
                    genderPicker
                        .padding(.top, 16)
                }

                FormUnderlineField(
                    label: L10n.editMomPhone,
                    placeholder: L10n.editMomPhonePlaceholder,
                    text: Bindable(model).phone,
                    keyboard: .phonePad
                )
                .padding(.top, 22)

                FormUnderlineField(
                    label: L10n.formCity(kind: model.kind),
                    placeholder: L10n.setupCityPlaceholder,
                    text: Bindable(model).cityQuery
                )
                .padding(.top, 22)
                .autocorrectionDisabled()
                .onChange(of: model.cityQuery) { _, _ in
                    model.cityQueryEdited()
                }

                if !model.citySuggestions.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(model.citySuggestions) { city in
                            Button {
                                model.choose(city)
                            } label: {
                                CityMatchRow(match: city)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .background(Palette.background.opacity(0.6), in: .rect(cornerRadius: 12))
                    .padding(.top, 4)
                }

                if !model.isCityResolved {
                    Text(L10n.formCityPickHint)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.inkSecondary)
                        .padding(.top, 8)
                }

                FormUnderlineValue(label: L10n.formMorning, value: model.checkinTime, monospaced: true) {
                    ForEach(TodayViewModel.timeOptions, id: \.self) { time in
                        Button(time) { model.checkinTime = time }
                    }
                }
                .padding(.top, 22)

                FormUnderlineValue(
                    label: L10n.windowLabel,
                    value: L10n.windowHours(model.windowMinutes / 60),
                    monospaced: true
                ) {
                    ForEach([120, 180, 240], id: \.self) { minutes in
                        Button(L10n.windowHours(minutes / 60)) {
                            model.pickWindow(minutes, premium: purchases.gatesOpen)
                        }
                    }
                }
                .padding(.top, 22)

                FormUnderlineValue(
                    label: L10n.eveningLabel,
                    value: model.eveningTime ?? L10n.eveningOff,
                    monospaced: model.eveningTime != nil
                ) {
                    Button(L10n.eveningOff) { model.pickEvening(nil, premium: purchases.gatesOpen) }
                    ForEach(Self.eveningOptions, id: \.self) { time in
                        Button(time) { model.pickEvening(time, premium: purchases.gatesOpen) }
                    }
                }
                .padding(.top, 22)

                FormUnderlineValue(
                    label: L10n.formBotLanguage,
                    value: model.botLang == "en" ? "English" : "Русский"
                ) {
                    Button("Русский") { model.botLang = "ru" }
                    Button("English") { model.botLang = "en" }
                }
                .padding(.top, 22)

                if !model.isWaiting {
                    remindersRow
                        .padding(.top, 22)
                }

                if model.premiumRefused || model.saveFailed {
                    Text(model.premiumRefused ? L10n.profilePremiumNeeded : L10n.profileSaveFailed)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.alert)
                        .lineSpacing(3)
                        .padding(.top, 12)
                }

                FormPrimaryButton(
                    title: L10n.medsSave,
                    isEnabled: model.canSave,
                    isBusy: model.isSaving
                ) {
                    Task {
                        if await model.save() {
                            dismiss()
                        }
                    }
                }
                .padding(.top, 24)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 20)
            .background(Palette.card, in: .rect(cornerRadius: 24))
            .shadow(color: Palette.shade.opacity(0.05), radius: 16, y: 6)
            .padding(.horizontal, 20)
            .padding(.top, 12)

            medsRow
            archiveButton
            removeButton
        }
        .scrollPosition($scrollPosition)
        .background(Palette.background)
        .navigationTitle(L10n.editTitle(kind: model.kind))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.load(parentId: parentId, using: dependencies.checkinService)
            await purchases.load()
        }
        .sheet(isPresented: $isShowingPaywall) { PaywallSheet() }
        .onChange(of: model.wantsPaywall) { _, wants in
            if wants {
                isShowingPaywall = true
                model.paywallShown()
            }
        }
        .onChange(of: model.removalError) { _, error in
            guard error != nil else { return }
            withAnimation { scrollPosition.scrollTo(edge: .bottom) }
        }
        .confirmDialog(
            L10n.remindersStopConfirm,
            message: L10n.remindersOffHint,
            actionTitle: L10n.remindersStopAction,
            isPresented: $isConfirmingArchive
        ) {
            Task {
                if await model.setArchived(true) { dismiss() }
            }
        }
        .confirmDialog(
            L10n.familyRemoveConfirm(model.name),
            actionTitle: L10n.familyRemoveAction,
            isPresented: $isConfirmingRemoval
        ) {
            Task {
                if await model.remove() { dismiss() }
            }
        }
    }

    // MARK: - Reminders

    private var remindersRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            FormUnderlineValue(label: L10n.remindersLabel, value: model.remindersValue) {
                switch model.reminders {
                case .on:
                    ForEach([1, 3, 7, 30], id: \.self) { days in
                        Button(L10n.remindersPauseDays(days)) {
                            Task { await model.pause(days: days) }
                        }
                    }
                case .paused:
                    Button(L10n.remindersExtendWeek) {
                        Task { await model.pause(days: 7) }
                    }
                    Button(L10n.remindersResume) {
                        Task { await model.resume() }
                    }
                case .off:
                    Button(L10n.remindersTurnOn) {
                        Task { _ = await model.setArchived(false) }
                    }
                }
            }
            .disabled(model.isChangingReminders)
            Text(model.reminders == .off ? L10n.remindersOffHint : L10n.remindersPauseHint)
                .font(.system(size: 13))
                .foregroundStyle(Palette.inkSecondary)
                .lineSpacing(3)
        }
    }

    // MARK: - Medications

    @ViewBuilder
    private var medsRow: some View {
        if let parentId, !model.isWaiting, model.reminders != .off {
            NavigationLink(value: Route.medications(parentId)) {
                HStack(spacing: 12) {
                    Image(systemName: "pills")
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.accentBright)
                    Text(L10n.todayMedications)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Palette.ink)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.accent.opacity(0.7))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .background(Palette.card, in: .rect(cornerRadius: 20))
                .shadow(color: Palette.shade.opacity(0.04), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.top, 14)
        }
    }

    @ViewBuilder
    private var archiveButton: some View {
        if model.reminders != .off {
            Button {
                isConfirmingArchive = true
            } label: {
                Text(L10n.remindersStop)
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .padding(.top, 8)
        }
    }

    // MARK: - Invite

    private var genderPicker: some View {
        HStack(spacing: 8) {
            ForEach(["f", "m"], id: \.self) { gender in
                Button {
                    model.gender = gender
                } label: {
                    Text(gender == "f" ? L10n.parentGenderF : L10n.parentGenderM)
                        .font(.system(size: 14, weight: model.gender == gender ? .semibold : .regular))
                        .foregroundStyle(model.gender == gender ? .white : Palette.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            model.gender == gender ? Palette.accent : Palette.background,
                            in: .capsule
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var inviteBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.familyMomWaiting)
                .font(Typography.display(20))
                .foregroundStyle(Palette.ink)

            Text(L10n.waitingText(kind: model.kind))
                .font(.system(size: 14))
                .foregroundStyle(Palette.inkSecondary)
                .lineSpacing(3)

            if let url = model.inviteURL {
                ShareLink(item: url) {
                    inviteButtonLabel(Text(L10n.waitingShare(kind: model.kind)))
                }
            } else {
                Button {
                    Task { await model.refreshInvite() }
                } label: {
                    inviteButtonLabel(
                        model.isRefreshingInvite ? nil : Text(L10n.waitingNewLink)
                    )
                }
                .disabled(model.isRefreshingInvite)
            }

            Text(L10n.waitingHint(kind: model.kind))
                .font(.system(size: 12.5))
                .foregroundStyle(Palette.inkSecondary.opacity(0.75))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func inviteButtonLabel(_ title: Text?) -> some View {
        Group {
            if let title {
                Label { title } icon: { Image(systemName: "paperplane.fill") }
            } else {
                ProgressView().tint(.white)
            }
        }
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(Palette.accent, in: .rect(cornerRadius: 14))
    }

    // MARK: - Remove

    @ViewBuilder
    private var removeButton: some View {
        if model.canRemove {
            VStack(spacing: 0) {
                if let error = model.removalError {
                    Text(error == .last ? L10n.familyRemoveLast : L10n.familyRemoveFailed)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.alert)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .padding(.horizontal, 20)
                }

                Button(role: .destructive) {
                    isConfirmingRemoval = true
                } label: {
                    Text(L10n.familyRemoveParent)
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.alert)
                        .opacity(model.isRemoving ? 0 : 1)
                        .overlay {
                            if model.isRemoving { ProgressView() }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .disabled(model.isRemoving)
            }
            .padding(.top, 8)
        }
    }

}

// MARK: - View Model

@Observable
@MainActor
final class ParentEditViewModel {
    enum RemovalError {
        case failed
        case last
    }

    var name = ""
    var phone = ""
    var cityQuery = ""
    var selectedCity: City?
    var checkinTime = "09:00"
    var botLang = "ru"
    private(set) var isWaiting = false
    private(set) var inviteCode: String?
    private(set) var isRefreshingInvite = false
    private(set) var isSaving = false
    private(set) var saveFailed = false
    private(set) var premiumRefused = false
    private var timezone = "Europe/Moscow"

    let citySearch = CitySearch()

    var citySuggestions: [CitySearch.Match] {
        guard selectedCity == nil else { return [] }
        return citySearch.matches
    }

    var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && isCityResolved && !isSaving
    }

    var isCityResolved: Bool {
        selectedCity != nil || cityQuery == loadedCity
    }

    func choose(_ match: CitySearch.Match) {
        Task {
            guard let city = await citySearch.resolve(match) else { return }
            selectedCity = city
            timezone = city.timezone
            cityQuery = match.title
            citySearch.clear()
        }
    }

    func cityQueryEdited() {
        if let selected = selectedCity {
            guard !selected.matches(cityQuery) else {
                citySearch.clear()
                return
            }
            selectedCity = nil
        }
        guard cityQuery != loadedCity else {
            citySearch.clear()
            return
        }
        citySearch.update(query: cityQuery)
    }

    private var loadedCity = ""

    private(set) var parentId: UUID?
    private(set) var canRemove = false
    private(set) var isRemoving = false
    private(set) var removalError: RemovalError?
    private(set) var kind: Parent.Kind = .mom
    var gender = "f"
    private(set) var eveningTime: String?
    private(set) var eveningChanged = false
    private var savedEveningTime: String?
    private(set) var windowMinutes = 180
    private(set) var windowChanged = false
    private var savedWindowMinutes = 180
    private(set) var wantsPaywall = false
    private(set) var reminders: Parent.Reminders = .on
    private(set) var isChangingReminders = false
    private var service: (any CheckinService)?

    func load(parentId: UUID?, using service: any CheckinService) async {
        self.parentId = parentId
        self.service = service
        guard let snapshot = try? await service.todaySnapshot() else { return }
        let member = snapshot.everyone.first { $0.parent.id == parentId } ?? snapshot
        canRemove = snapshot.everyone.count > 1
        isWaiting = member.isWaitingParent
        inviteCode = member.inviteCode
        kind = member.parent.kind
        gender = member.parent.gender.rawValue
        eveningTime = member.parent.eveningTime
        savedEveningTime = eveningTime
        windowMinutes = member.parent.windowMinutes
        savedWindowMinutes = windowMinutes
        name = member.parent.displayName
        phone = member.parent.phone ?? ""
        loadedCity = member.parent.cityName
        cityQuery = member.parent.cityName
        timezone = member.parent.timezone
        checkinTime = member.parent.checkinTime
        botLang = member.parent.botLanguage
        reminders = member.parent.reminders
        selectedCity = City.all.first { $0.matches(member.parent.cityName) }
    }

    // MARK: Reminders

    var remindersValue: String {
        switch reminders {
        case .on: L10n.remindersOn
        case .paused(let until): L10n.pauseLine(until)
        case .off: L10n.remindersOff
        }
    }

    func pause(days: Int) async {
        guard let parentId else { return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timezone) ?? .current
        let parts = calendar.dateComponents([.year, .month, .day], from: .now)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        guard let todayUTC = utc.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day)) else {
            return
        }
        var base = todayUTC
        if case .paused(let until) = reminders, until > base {
            base = until
        }
        guard let until = utc.date(byAdding: .day, value: days, to: base) else { return }
        await changeReminders {
            try await FamilyAPI().setPause(parentId: parentId, until: until)
        }
    }

    func resume() async {
        guard let parentId else { return }
        await changeReminders {
            try await FamilyAPI().setPause(parentId: parentId, until: nil)
        }
    }

    func setArchived(_ archived: Bool) async -> Bool {
        guard let parentId else { return false }
        return await changeReminders {
            try await FamilyAPI().setArchived(parentId: parentId, archived: archived)
        }
    }

    @discardableResult
    private func changeReminders(_ change: () async throws -> Bool) async -> Bool {
        guard !isChangingReminders else { return false }
        isChangingReminders = true
        defer { isChangingReminders = false }
        let done = (try? await change()) ?? false
        if done, let service {
            await load(parentId: parentId, using: service)
        }
        return done
    }

    var inviteURL: URL? {
        guard let inviteCode else { return nil }
        return URL(string: "https://t.me/\(AppConfig.botHandle)?start=inv_\(inviteCode)")
    }

    func refreshInvite() async {
        guard let parentId, !isRefreshingInvite else { return }
        isRefreshingInvite = true
        defer { isRefreshingInvite = false }
        inviteCode = try? await FamilyAPI().parentInviteCode(parentId: parentId)
    }

    func pickWindow(_ minutes: Int, premium: Bool) {
        guard minutes != windowMinutes else { return }
        if !premium {
            wantsPaywall = true
            return
        }
        windowMinutes = minutes
        windowChanged = true
    }

    func pickEvening(_ time: String?, premium: Bool) {
        if time != nil && !premium {
            wantsPaywall = true
            return
        }
        eveningTime = time
        eveningChanged = true
    }

    func paywallShown() {
        wantsPaywall = false
    }

    func remove() async -> Bool {
        guard let parentId, !isRemoving else { return false }
        isRemoving = true
        removalError = nil
        defer { isRemoving = false }
        guard let isRemoved = try? await FamilyAPI().removeParent(id: parentId) else {
            removalError = .failed
            return false
        }
        guard !isRemoved else { return true }
        guard let family = try? await service?.todaySnapshot().everyone else {
            removalError = .failed
            return false
        }
        guard family.contains(where: { $0.parent.id == parentId }) else { return true }
        removalError = family.count == 1 ? .last : .failed
        return false
    }

    func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        saveFailed = false
        premiumRefused = false
        defer { isSaving = false }
        let isCityChanged = cityQuery != loadedCity
        let city = isCityChanged ? (selectedCity?.displayName ?? cityQuery) : loadedCity
        let tz = isCityChanged ? (selectedCity?.timezone ?? timezone) : timezone
        do {
            try await FamilyAPI().updateParent(
                name: name,
                city: city,
                timezone: tz,
                checkinTime: checkinTime,
                phone: phone,
                parentId: parentId,
                botLanguage: botLang,
                gender: gender
            )
            var refusals = 0
            var failures = 0
            if eveningChanged, let parentId {
                let saved = try? await FamilyAPI().setEveningTime(parentId: parentId, time: eveningTime)
                if saved == true {
                    savedEveningTime = eveningTime
                } else {
                    eveningTime = savedEveningTime
                    if saved == false { refusals += 1 } else { failures += 1 }
                }
                eveningChanged = false
            }
            if windowChanged, let parentId {
                let saved = try? await FamilyAPI().setWindow(parentId: parentId, minutes: windowMinutes)
                if saved == true {
                    savedWindowMinutes = windowMinutes
                } else {
                    windowMinutes = savedWindowMinutes
                    if saved == false { refusals += 1 } else { failures += 1 }
                }
                windowChanged = false
            }
            saveFailed = failures > 0
            premiumRefused = failures == 0 && refusals > 0
            return refusals + failures == 0
        } catch {
            saveFailed = true
            return false
        }
    }
}

#Preview {
    NavigationStack { ParentEditView(parentId: nil) }
        .environment(AppRouter())
}
