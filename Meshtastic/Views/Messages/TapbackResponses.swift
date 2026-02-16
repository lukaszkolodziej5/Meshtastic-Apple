import SwiftUI
import OSLog
import CoreData

struct TapbackResponses: View {
	@Environment(\.managedObjectContext) var context
	@Environment(\.colorScheme) var colorScheme

	let message: MessageEntity
	let onRead: () -> Void
	let onTapReaction: (String) -> Void

	// FetchRequest to get tapback/emoji replies to this message
	@FetchRequest private var tapbacks: FetchedResults<MessageEntity>

	init(message: MessageEntity, onRead: @escaping () -> Void, onTapReaction: @escaping (String) -> Void) {
		self.message = message
		self.onRead = onRead
		self.onTapReaction = onTapReaction

		// Configure FetchRequest for tapbacks
		let request: NSFetchRequest<MessageEntity> = MessageEntity.fetchRequest()
		request.sortDescriptors = [
			NSSortDescriptor(key: "messageTimestamp", ascending: true)
		]
		request.predicate = NSPredicate(
			format: "replyID == %lld",
			message.messageId
		)
		_tapbacks = FetchRequest(fetchRequest: request)
	}

	@ViewBuilder
	var body: some View {
		// Filter only emoji and emoji-only messages
		let emojiTapbacks = tapbacks.filter { $0.isEmoji || $0.isEmojiOnlyReply }

		if !emojiTapbacks.isEmpty {
			// Group tapbacks by emoji
			let groupedTapbacks = Dictionary(grouping: emojiTapbacks) { tapback in
				tapback.messagePayload ?? ""
			}

			// Display as small bubbles attached to the message (like on Android)
			HStack(spacing: 4) {
				ForEach(Array(groupedTapbacks.keys.prefix(5)), id: \.self) { emoji in
					let tapbacksForEmoji = groupedTapbacks[emoji] ?? []
					let count = tapbacksForEmoji.count

					HStack(spacing: 2) {
						if let image = emoji.image(fontSize: 14) {
							Image(uiImage: image)
								.font(.system(size: 14))
						}

						if count > 1 {
							Text("\(count)")
								.font(.caption2)
								.fontWeight(.bold)
								.foregroundColor(colorScheme == .dark ? .white : .black)
						}
					}
					.padding(.horizontal, 6)
					.padding(.vertical, 4)
					.background(
						RoundedRectangle(
							cornerRadius: count > 1 ? 8 : 14,
							style: .continuous
						)
						.fill(
							colorScheme == .dark
								? Color(white: 0.3, opacity: 0.5)
								: Color(white: 0.85, opacity: 0.6)
						)
					)
					.overlay(
						RoundedRectangle(
							cornerRadius: count > 1 ? 8 : 14,
							style: .continuous
						)
						.stroke(
							colorScheme == .dark
								? Color.white.opacity(0.2)
								: Color.gray.opacity(0.3),
							lineWidth: 1
						)
					)
					.onTapGesture {
						onTapReaction(emoji)
					}
					.onAppear {
						// Mark all tapbacks in this group as read
						for tapback in tapbacksForEmoji where !tapback.read {
							tapback.read = true
						}

						do {
							try context.save()
							Logger.data.info("📖 Read \(count) tapback(s) for emoji: \(emoji, privacy: .public)")
							onRead()
						} catch {
							Logger.data.error("Failed to read tapbacks: \(error.localizedDescription, privacy: .public)")
						}
					}
				}

				// If there are more than 5 different emojis, show a counter
				if groupedTapbacks.keys.count > 5 {
					Text("+\(groupedTapbacks.keys.count - 5)")
						.font(.caption2)
						.fontWeight(.medium)
						.foregroundColor(colorScheme == .dark ? .white.opacity(0.7) : .gray)
						.padding(.horizontal, 6)
						.padding(.vertical, 4)
						.background(
							RoundedRectangle(cornerRadius: 8, style: .continuous)
								.fill(
									colorScheme == .dark
										? Color(white: 0.3, opacity: 0.5)
										: Color(white: 0.85, opacity: 0.6)
								)
						)
						.overlay(
							RoundedRectangle(cornerRadius: 8, style: .continuous)
								.stroke(
									colorScheme == .dark
										? Color.white.opacity(0.2)
										: Color.gray.opacity(0.3),
									lineWidth: 1
								)
						)
				}
			}
		}
	}
}
