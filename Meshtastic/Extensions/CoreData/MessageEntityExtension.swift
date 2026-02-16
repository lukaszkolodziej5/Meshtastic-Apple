//
//  MessageEntityExtension.swift
//  Meshtastic
//
//  Created by Ben on 8/22/23.
//

import CoreData
import CoreLocation
import Foundation
import MapKit
import SwiftUI

extension MessageEntity {
	var timestamp: Date {
		let time = messageTimestamp
		return Date(timeIntervalSince1970: TimeInterval(time))
	}

	var canRetry: Bool {
		let re = RoutingError(rawValue: Int(ackError))
		return re?.canRetry ?? false
	}

	/// Check if this message is a reply that contains only emoji (no text or only emoji characters)
	var isEmojiOnlyReply: Bool {
		guard replyID > 0 else { return false }
		guard let text = messagePayload?.trimmingCharacters(in: .whitespacesAndNewlines),
			  !text.isEmpty else { return false }

		// Use grapheme clusters to count user-perceived characters, which is important for emojis that can be composed of multiple Unicode scalars
		let graphemes = Array(text)
		guard graphemes.count <= 5 else { return false }

		// Check if the text contains only emoji/symbol characters
		let emojiPattern = #"^[\p{Emoji}\p{Emoji_Presentation}\p{Emoji_Modifier}\p{Emoji_Modifier_Base}\p{Emoji_Component}\u{200D}\u{FE0F}\u{FE0E}]+$"#
		guard let regex = try? NSRegularExpression(pattern: emojiPattern, options: []) else {
			return false
		}
		let range = NSRange(text.startIndex..., in: text)
		let isEmojiOnly = regex.firstMatch(in: text, options: [], range: range) != nil
		// Debug: log cases where replyID > 0, isEmoji == true, but not recognized as emoji-only reply

		return isEmojiOnly
	}

	var tapbacks: [MessageEntity] {
		let context = PersistenceController.shared.container.viewContext
		let fetchRequest = MessageEntity.fetchRequest()
		fetchRequest.sortDescriptors = [
			NSSortDescriptor(key: "messageTimestamp", ascending: true)
		]
		// Fetch all replies to this message
		fetchRequest.predicate = NSPredicate(
			format: "replyID == %lld",
			self.messageId
		)

		let allReplies = (try? context.fetch(fetchRequest)) ?? [MessageEntity]()
		// Filter only those that are emoji or emoji-only replies
		return allReplies.filter { $0.isEmoji || $0.isEmojiOnlyReply }
	}

	func displayTimestamp(aboveMessage: MessageEntity?) -> Bool {
		if let aboveMessage = aboveMessage {
			return aboveMessage.timestamp.addingTimeInterval(3600) < timestamp  // 60 minutes
		}
		return false  // First message will have no timestamp
	}

	func relayDisplay() -> String? {

		guard self.relayNode != 0 else { return nil }
		let context = PersistenceController.shared.container.viewContext

		let relaySuffix = Int64(self.relayNode & 0xFF)
		let request: NSFetchRequest<UserEntity> = UserEntity.fetchRequest()
		request.predicate = NSPredicate(
			format: "(num & 0xFF) == %lld",
			relaySuffix
		)

		do {
			let users = try context.fetch(request)

			// If exactly one match is found, return its name
			if users.count == 1, let name = users.first?.longName, !name.isEmpty {
				return "\(name)"
			}

			// If no exact match, find the node with the smallest hopsAway
			if let closestNode = users.min(by: { lhs, rhs in
				guard let lhsHops = lhs.userNode?.hopsAway,
					let rhsHops = rhs.userNode?.hopsAway
				else {
					return false
				}
				return lhsHops < rhsHops
			}), let name = closestNode.longName, !name.isEmpty {
				return "\(name)"
			}

			// Fallback to hex node number if no matches
			return String(format: "Node 0x%02X", UInt32(self.relayNode & 0xFF))

		} catch {
			return String(format: "Node 0x%02X", UInt32(self.relayNode & 0xFF))
		}
	}
}
