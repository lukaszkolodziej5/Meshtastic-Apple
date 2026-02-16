import CoreData
import MeshtasticProtobufs
import SwiftUI

struct ChannelMessageRow: View {
	@EnvironmentObject var appState: AppState
	@Environment(\.colorScheme) private var colorScheme

	// Core Data object observed for changes (like Tapbacks being received)
	@ObservedObject var message: MessageEntity

	let allMessages: FetchedResults<MessageEntity> // The full list for reply lookup
	let previousMessage: MessageEntity?
	let preferredPeripheralNum: Int
	let channel: ChannelEntity

	@Binding var replyMessageId: Int64
	@FocusState.Binding var messageFieldFocused: Bool
	@Binding var messageToHighlight: Int64
	let scrollView: ScrollViewProxy
	let onInteractionComplete: () -> Void
	let onTapReaction: (String) -> Void

	private var isCurrentUser: Bool {
		Int64(preferredPeripheralNum) == message.fromUser?.num
	}

	private var hasSamePrev: Bool {
		guard let prev = previousMessage else { return false }
		return prev.fromUser?.num == message.fromUser?.num
	}

	private var hasSameNext: Bool {
		guard let messageIndex = allMessages.firstIndex(where: { $0.messageId == message.messageId }),
			  messageIndex + 1 < allMessages.count else { return false }
		let nextMessage = allMessages[messageIndex + 1]
		return nextMessage.fromUser?.num == message.fromUser?.num
	}

	init(message: MessageEntity,
		 allMessages: FetchedResults<MessageEntity>,
		 previousMessage: MessageEntity?,
		 preferredPeripheralNum: Int,
		 channel: ChannelEntity,
		 replyMessageId: Binding<Int64>,
		 messageFieldFocused: FocusState<Bool>.Binding,
		 messageToHighlight: Binding<Int64>,
		 scrollView: ScrollViewProxy,
		 onInteractionComplete: @escaping () -> Void,
		 onTapReaction: @escaping (String) -> Void) {
		// Initialize ObservedObject with the concrete instance
		self._message = ObservedObject(initialValue: message)
		self.allMessages = allMessages
		self.previousMessage = previousMessage
		self.preferredPeripheralNum = preferredPeripheralNum
		self.channel = channel
		self._replyMessageId = replyMessageId
		self._messageFieldFocused = messageFieldFocused
		self._messageToHighlight = messageToHighlight
		self.scrollView = scrollView
		self.onInteractionComplete = onInteractionComplete
		self.onTapReaction = onTapReaction
	}

	var body: some View {
			VStack(alignment: .leading, spacing: 0) {

			// Timestamp Header
			if message.displayTimestamp(aboveMessage: previousMessage) {
				Text(message.timestamp.formatted(date: .abbreviated, time: .shortened))
					.font(.caption2)
					.foregroundColor(.gray)
					.frame(maxWidth: .infinity, alignment: .center)
					.padding(.vertical, 3)
			}

			// Main Message Row Content
			HStack(alignment: .bottom, spacing: 6) {
				if isCurrentUser { Spacer(minLength: 40) }
				// Node Detail Tap
				if !isCurrentUser {
					CircleText(text: message.fromUser?.shortName ?? "?", color: Color(UIColor(hex: UInt32(message.fromUser?.num ?? 0))), circleSize: 36)
						.onTapGesture(count: 2) {
							if let nodeNum = message.fromUser?.num {
								appState.router.navigateToNodeDetail(nodeNum: Int64(nodeNum))
							}
						}
				}

				VStack(alignment: isCurrentUser ? .trailing : .leading, spacing: 2) {
					let isDetectionSensorMessage = message.portNum == Int32(PortNum.detectionSensorApp.rawValue)

					// Sender Name Header
					if !isCurrentUser && message.fromUser != nil {
						HStack(spacing: 4) {
							Text(message.fromUser?.userId ?? "?")
								.font(.caption2)
								.foregroundColor(.secondary)
							Text(message.fromUser?.longName ?? "Unknown".localized)
								.font(.caption)
								.foregroundColor(.gray)
						}
						.padding(.bottom, 2)
					}

					VStack(alignment: .leading, spacing: 0) {
						// Reply Message Block - wewnątrz bąbelka
						if message.replyID > 0 {
							let messageReply = allMessages.first(where: { $0.messageId == message.replyID })

							Button {
								if let messageNum = messageReply?.messageId {
									withAnimation(.easeInOut(duration: 0.5)) {
										messageToHighlight = messageNum
									}
									scrollView.scrollTo(messageNum, anchor: .center)
									Task {
										DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
											withAnimation(.easeInOut(duration: 0.5)) {
												messageToHighlight = -1
											}
										}
									}
								}
							} label: {
								HStack(spacing: 4) {
									Image(systemName: "arrowshape.turn.up.left.fill")
										.symbolRenderingMode(.hierarchical)
										.imageScale(.small)
										.foregroundColor(.accentColor)
									Text(messageReply?.fromUser?.userId ?? "?")
										.foregroundColor(.secondary)
										.font(.caption2)
										.lineLimit(1)
									Text(messageReply?.messagePayload ?? "EMPTY MESSAGE")
										.foregroundColor(.secondary)
										.font(.caption)
										.lineLimit(1)
								}
								.padding(.vertical, 3)
								.padding(.horizontal, 6)
								.frame(maxWidth: .infinity, alignment: .leading)
							.background(Color.black.opacity(colorScheme == .dark ? 0.3 : 0.1))
								.cornerRadius(6)
							}
							.buttonStyle(PlainButtonStyle())
							.padding(.bottom, 4)
						}
					}

					// Message Bubble
					HStack {
						MessageText(
							message: message,
							tapBackDestination: .channel(channel),
							isCurrentUser: isCurrentUser,
							hasSamePrev: hasSamePrev,
							hasSameNext: hasSameNext,
							onReply: {
								self.replyMessageId = message.messageId
								self.messageFieldFocused = true
							},
							onRead: onInteractionComplete
						)

						if isCurrentUser && message.canRetry {
							RetryButton(message: message, destination: .channel(channel))
						}
					}

					// ACK Status / Error
					HStack {
						let ackErrorVal = RoutingError(rawValue: Int(message.ackError))
						if isCurrentUser && message.receivedACK {
							Text("\(ackErrorVal?.display ?? "Empty Ack Error")").fixedSize(horizontal: false, vertical: true)
								.foregroundStyle(ackErrorVal?.color ?? Color.red).font(.caption2)
						} else if isCurrentUser && message.ackError == 0 {
							Text("Waiting to be acknowledged. . .").font(.caption2).foregroundColor(.orange)
						} else if isCurrentUser && !isDetectionSensorMessage {
							Text("\(ackErrorVal?.display ?? "Empty Ack Error")").fixedSize(horizontal: false, vertical: true)
								.foregroundStyle(ackErrorVal?.color ?? Color.red).font(.caption2)
						}
					}

					// Tapback Responses (reakcje jako małe bąbelki poniżej wiadomości)
					TapbackResponses(message: message, onRead: onInteractionComplete, onTapReaction: onTapReaction)
						.padding(.top, 2)
				}

				if !isCurrentUser { Spacer(minLength: 40) }
			}
			.padding(.horizontal, 8)
			.padding(.vertical, 2)
			.frame(maxWidth: .infinity)

		}
		.id(message.messageId) // ID for scrolling/highlighting
	}
}
