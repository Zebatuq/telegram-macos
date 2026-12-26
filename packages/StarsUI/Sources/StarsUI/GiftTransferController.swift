import PlatformServices
import AppAnalytics
import Foundation
import LoomCore
import TelegramUtils
import FeatureNavigation
import HiddenChats
import InputDataUI
import SwiftSignalKit
import TelegramTheme
import TelegramContext
import TelegramCore

func presentGiftTransfer(
    context: any AccountContextProtocol,
    window: PlatformWindow,
    analyticsPeerId: EnginePeer.Id,
    inherited: AnalyticsContext?,
    gift: StarGift.UniqueGift,
    reference: StarGiftReference,
    giftsContext: ProfileGiftsContext,
    canExportDate: Int32?,
    transferStars: Int64?,
    transfer: @escaping (Bool, EnginePeer.Id) -> Signal<Never, TransferStarGiftError>?,
    transferred: @escaping () -> Void
) {
    let analyticsContext = Analytics.shared.captureContext(engine: context.engine, peerId: analyticsPeerId, inherited: inherited ?? Analytics.shared.unresolvedContext())
    let presentation = analyticsContext.beginPresentation()
    defer { withExtendedLifetime(presentation) {} }
    let avatars = LoomPeerAvatars.make(account: context.account, fallback: nil)
    let destination = (StarsHooks.shared.restrictGiftResaleToStars ? nil : canExportDate).flatMap { _ in
        (AppActions.perform(.starsGiftTransferBlockchainOption, context, (window, gift, reference, giftsContext, analyticsContext)) ?? nil)
            ?? blockchainDestination(context: context, window: window, gift: gift, reference: reference, analyticsContext: analyticsContext)
    }
    guard let controller = LoomScreens.modal("stars.gift.transfer", context: context, state: [
        "destinationTitle": destination.map { .string($0.title) } ?? .null, "destinationIcon": destination.map { .string($0.icon) } ?? .null,
        "exportDate": canExportDate.map { .int(Int($0)) } ?? .null
    ], native: ["images": avatars]) else { return }
    let screen = controller.screen
    screen.onPublish = { [weak window, weak screen] value in
        guard let screen else { return }
        if value == .string("blockchain") {
            if let canExportDate, Date().timeIntervalSince1970 >= Double(canExportDate) { destination?.action() }
            return
        }
        guard let id = Int64(value.text).map(EnginePeer.Id.init),
              HiddenChatsContext.context(for: context.account).current.isVisible(id),
              let stored = avatars.peer(id), id != context.peerId, !EnginePeer(stored).isDeleted else {
            _ = screen.handle("recipientUnavailable")
            return
        }
        let peer = EnginePeer(stored)
        switch peer {
        case let .user(user) where user.botInfo == nil: break
        case let .channel(channel):
            guard case .broadcast = channel.info else {
                _ = screen.handle("recipientUnavailable")
                return
            }
        default:
            _ = screen.handle("recipientUnavailable")
            return
        }
        let transferContext = analyticsContext.restricting(peerId: id)
        let lifetime = transferContext.beginPresentation()
        guard let page = LoomScreens.controller("stars.gift.transfer.confirm", context: context,
            state: ["giftRecord": gift.loomRecord, "peerId": .string(String(peer.id.toInt64())), "stars": transferStars.map { .int(Int($0)) } ?? .null],
            native: ["stickers": gift.file.map { [$0] } ?? []]) as? LoomScreenController else {
            lifetime.end()
            _ = screen.handle("recipientUnavailable")
            return
        }
        page.analyticsContext = transferContext
        page.onPublish = { [weak screen, weak window] value in
            guard let window, value == true || value == "topup" else { return }
            let presentation = transferContext.beginPresentation()
            defer { withExtendedLifetime(presentation) {} }
            if value == "topup", let transferStars, transferStars > 0 {
                context.showStars(.buy(amount: transferStars), in: window, analyticsContext: transferContext)
                return
            }
            _ = screen?.handle("transferAccepted")
            if let signal = transfer(starGiftTransferIsPrepaid(transferStars), peer.id) {
                startStarGiftTransfer(signal, analytics: transferContext, window: { context.hostWindow })
            }
            transferred()
        }
        page.onDeinit = { lifetime.end() }
        screen.pushPage(page, event: "")
    }
    presentPaymentChild(controller, analyticsContext: analyticsContext, for: window)
}

private func blockchainDestination(context: any AccountContextProtocol, window: PlatformWindow, gift: StarGift.UniqueGift, reference: StarGiftReference, analyticsContext: AnalyticsContext) -> (title: String, icon: String, action: () -> Void) {
    (title: L.gift.transferSendViaBlockchain, icon: "ton", action: {
        let presentation = analyticsContext.beginPresentation()
        let data = ModalAlertData(title: nil, info: L.gift.withdrawText(gift.title + " #\(gift.number)"), description: nil, ok: L.gift.withdrawProceed, options: [], header: TransferUniqueGiftHeader.header(gift: gift, toPeer: .init(context.myPeer!), context: context), footer: makeStarGiftAttributesFooter(gift: gift), width: 340, showCloseButton: true)
        showModalAlert(for: window, data: data, completion: { _ in
            let withdrawal = { context.engine.payments.requestStarGiftWithdrawalUrl(reference: reference, password: $0) |> deliverOnMainQueue }
            let open: (String) -> Void = { LinkHooks.shared.openExternalLink($0, false) }
            _ = analyticsContext.preservingPresentation(withdrawal(nil)).start(next: open, error: { error in
                switch error {
                case .limitExceeded: showGiftTransferError(window: window, info: L.login.floodWait, analyticsContext: analyticsContext)
                case let .serverProvided(text): showGiftTransferError(window: window, info: text, analyticsContext: analyticsContext)
                default:
                    requestGiftPassword(context: context, window: context.window, title: L.gift.withdrawTitle, analyticsContext: analyticsContext) { password in
                        withdrawal(password) |> afterNext(open) |> ignoreValues |> mapError { error in
                            switch error {
                            case .invalidPassword: return "wrong"
                            case .limitExceeded: return L.login.floodWait
                            case .generic: return ""
                            default: return L.monetization.withdrawErrorText
                            }
                        }
                    }
                }
            })
        }, onDeinit: { presentation.end() })
    })
}

public func requestGiftPassword(context: any AccountContextProtocol, window: PlatformWindow, title: String, analyticsContext: AnalyticsContext, checker: @escaping (String) -> Signal<Never, String>) {
    guard let modal = LoomScreens.modal("input.password", context: context, state: ["promptTitle": .record(["text": .string(title)]), "description": .string(L.monetization.withdrawEnterPasswordText)],
                                        native: ["check": { analyticsContext.preservingPresentation(checker($0)) } as (String) -> Signal<Never, String>]) else { return }
    presentPaymentChild(modal, analyticsContext: analyticsContext, for: window)
}

private func showGiftTransferError(window: PlatformWindow, info: String, analyticsContext: AnalyticsContext) {
    let presentation = analyticsContext.beginPresentation()
    LoomAppUI.info(info, for: window) { _ in presentation.end() }
}
