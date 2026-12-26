import InputDataUI; import ChatModeTypes; import TelegramUtils
import TelegramCore
import Postbox
import SwiftSignalKit
import TelegramContext

extension ChatController {
    func installPinnedActions() {
        let context = self.context
        let chatInteraction = self.chatInteraction
        let peerId: PeerId = self.chatInteraction.peerId
        chatInteraction.focusPinnedMessageId = { [weak self] messageId in
            if let self, self.mode.customChatContents != nil {
                self.customPinnedIndex.set(self.customPinnedIndexValue.modify { $0 + 1 })
            }
            self?.chatInteraction.focusMessageId(nil, .init(messageId: messageId, string: nil), .CenterActionEmpty { [weak self] in
                self?.chatInteraction.update({$0.withUpdatedTempPinnedMaxId(messageId)})
            })
        }

        chatInteraction.updatePinned = { [weak self] pinnedId, dismiss, silent, forThisPeerOnlyIfPossible in
            guard let self else { return }
            guard self.chatInteraction.presentation.canUnpinFromHeader else {
                if dismiss {
                    self.chatInteraction.update { $0.updatedInterfaceState { $0.withAddedDismissedPinnedIds([pinnedId]) } }
                }
                return
            }
            let pinnedUpdate: PinnedMessageUpdate = dismiss ? .clear(id: pinnedId) : .pin(id: pinnedId, silent: silent, forThisPeerOnlyIfPossible: forThisPeerOnlyIfPossible)
            let update = context.engine.messages.requestUpdatePinnedMessage(peerId: self.chatInteraction.peerId, update: pinnedUpdate) |> `catch` { _ in Signal<Void, NoError>.complete() }
            guard let request = self.chatInteraction.messageWait(update, on: pinnedId) else { return }
            let verify = dismiss ? chatAsk(L.chat.confirmUnpin, title: L.chat.confirmUnpinHeader, ok: L.chat.confirmUnpinOK, in: context) |> map { $0.ok } |> filter { $0 } : .single(true)
            self.run(.pin(pinnedId), (verify |> mapToSignal { _ in request }).start())
        }

        chatInteraction.openPinnedMessages = { [weak self, unowned context] messageId in
            guard let `self` = self else {
                return
            }
            let controller = LoomScreens.controller("chat.screen", context: context, native: ["location": self.chatLocation, "mode": ChatMode.pinned, "focus": ChatFocusTarget(messageId: messageId) as Any]) as! LoomScreenController
            ChatController.binding(controller)?.chatInteraction.pinnedMessagesOpener = self
            self.navigationController?.push(controller)
        }

        chatInteraction.unpinAllMessages = { [weak self, unowned context] in
            guard let self else {
                return
            }
            let pinned = self.chatInteraction.presentation.pinnedMessageId
            guard self.chatInteraction.presentation.canPinMessageInPeer else {
                self.chatInteraction.update { $0.updatedInterfaceState { $0.withAddedDismissedPinnedIds(pinned?.others ?? []) } }
                self.navigationController?.back()
                return
            }
            LoomAppUI.ask(L.chat.unpinAllMessagesConfirmation(pinned?.totalCount ?? 1), ok: L.chat.confirmUnpinOK, cancel: L.modal.cancel, for: context.window) { [weak self] answer in
                guard answer.ok else { return }
                _ = (context.engine.messages.requestUnpinAllMessages(peerId: peerId, threadId: self?.chatLocation.threadId)
                    |> deliverOnMainQueue).start(completed: { [weak self] in
                    self?.navigationController?.back()
                })
            }
        }
    }
}
