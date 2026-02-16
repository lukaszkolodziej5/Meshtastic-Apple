import MeshtasticProtobufs
import OSLog
import SwiftUI
import DatadogSessionReplay

/// Returns a shape for a message bubble based on its position in a sequence.
func getMessageBubbleShape(
	cornerRadius: CGFloat,
	isSender: Bool,
	hasSamePrev: Bool = false,
	hasSameNext: Bool = false
) -> RoundedCorners {
	let square: CGFloat = 0
	let round = cornerRadius

	if isSender {
		// Sent messages are on the right.
		return RoundedCorners(
			topLeft: round,
			topRight: hasSamePrev ? square : round,
			bottomLeft: round,
			bottomRight: hasSameNext ? square : round
		)
	} else {
		// Received messages are on the left.
		return RoundedCorners(
			topLeft: hasSamePrev ? square : round,
			topRight: round,
			bottomLeft: hasSameNext ? square : round,
			bottomRight: round
		)
	}
}

/// A custom shape that allows individual corner radii
struct RoundedCorners: Shape {
	var topLeft: CGFloat = 0
	var topRight: CGFloat = 0
	var bottomLeft: CGFloat = 0
	var bottomRight: CGFloat = 0

	func path(in rect: CGRect) -> Path {
		var path = Path()

		let width = rect.width
		let height = rect.height

		// Start from top-left, moving clockwise
		path.move(to: CGPoint(x: rect.minX + topLeft, y: rect.minY))

		// Top edge to top-right corner
		path.addLine(to: CGPoint(x: rect.maxX - topRight, y: rect.minY))
		if topRight > 0 {
			path.addArc(
				center: CGPoint(x: rect.maxX - topRight, y: rect.minY + topRight),
				radius: topRight,
				startAngle: .degrees(-90),
				endAngle: .degrees(0),
				clockwise: false
			)
		}

		// Right edge to bottom-right corner
		path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - bottomRight))
		if bottomRight > 0 {
			path.addArc(
				center: CGPoint(x: rect.maxX - bottomRight, y: rect.maxY - bottomRight),
				radius: bottomRight,
				startAngle: .degrees(0),
				endAngle: .degrees(90),
				clockwise: false
			)
		}

		// Bottom edge to bottom-left corner
		path.addLine(to: CGPoint(x: rect.minX + bottomLeft, y: rect.maxY))
		if bottomLeft > 0 {
			path.addArc(
				center: CGPoint(x: rect.minX + bottomLeft, y: rect.maxY - bottomLeft),
				radius: bottomLeft,
				startAngle: .degrees(90),
				endAngle: .degrees(180),
				clockwise: false
			)
		}

		// Left edge to top-left corner
		path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + topLeft))
		if topLeft > 0 {
			path.addArc(
				center: CGPoint(x: rect.minX + topLeft, y: rect.minY + topLeft),
				radius: topLeft,
				startAngle: .degrees(180),
				endAngle: .degrees(270),
				clockwise: false
			)
		}

		path.closeSubpath()
		return path
	}
}

struct MessageText: View {
	static let linkBlue = Color(red: 0.4627, green: 0.8392, blue: 1) /* #76d6ff */
	static let localeDateFormat = DateFormatter.dateFormat(
		fromTemplate: "yyMMddjmmssa",
		options: 0,
		locale: Locale.current
	)
	static let localeTimeFormat = DateFormatter.dateFormat(
		fromTemplate: "jmmssa",
		options: 0,
		locale: Locale.current
	)
	static let dateFormatString = (localeDateFormat ?? "MM/dd/YY j:mm:ss:a")
	static let timeFormatString = (localeTimeFormat ?? "j:mm:ss:a")
	@Environment(\.managedObjectContext) var context
	@Environment(\.colorScheme) private var colorScheme
	@EnvironmentObject var accessoryManager: AccessoryManager

	let message: MessageEntity
	let tapBackDestination: MessageDestination
	let isCurrentUser: Bool
	let hasSamePrev: Bool
	let hasSameNext: Bool
	let onReply: () -> Void
	let onRead: () -> Void
	// State for handling channel URL sheet
	@State private var saveChannelLink: SaveChannelLinkData?
	@State private var isShowingDeleteConfirmation = false

	@FocusState private var isTapbackInputFocused: Bool
	@State private var tapbackText = ""

	var body: some View {
		SessionReplayPrivacyView(textAndInputPrivacy: .maskAll) {
			messageContent
				.environment(\.openURL, OpenURLAction { url in
					handleURL(url)
				})
				.sheet(item: $saveChannelLink) { link in
					SaveChannelQRCode(
						channelSetLink: link.data,
						addChannels: link.add,
						accessoryManager: accessoryManager
					)
					.presentationDetents([.large])
					.presentationDragIndicator(.visible)
				}
				.confirmationDialog(
					"Are you sure you want to delete this message?",
					isPresented: $isShowingDeleteConfirmation,
					titleVisibility: .visible
				) {
					Button("Delete Message", role: .destructive) {
						deleteMessage()
					}
					Button("Cancel", role: .cancel) {}
				}
		}
	}

	private var messageContent: some View {
		let markdownText = LocalizedStringKey(message.messagePayloadMarkdown ?? (message.messagePayload ?? "EMPTY MESSAGE"))

		// Calculate background color
		let backgroundColor: Color = {
			let opacityValue = colorScheme == .dark ? 0.8 : 0.4
			if let userNum = message.fromUser?.num {
				return Color(UIColor(hex: UInt32(userNum))).opacity(opacityValue)
			} else {
				return Color(.systemGray3).opacity(opacityValue)
			}
		}()

		// Determine text color based on background lightness
		let textColor: Color = {
			if let userNum = message.fromUser?.num {
				let baseColor = UIColor(hex: UInt32(userNum))
				return baseColor.isLight() ? Color.black : Color.white
			} else {
				return Color.white
			}
		}()

		return VStack(alignment: .leading, spacing: 4) {
			Text(markdownText)
				.tint(Self.linkBlue)
				.foregroundColor(textColor)

			// SNR, RSSI, and Timestamp for received messages; Timestamp for sent messages
			if !isCurrentUser && message.snr != 0 {
				HStack(spacing: 8) {
					Text("SNR: \(String(format: "%.2f", message.snr))dB")
						.font(.caption2)
						.foregroundColor(textColor.opacity(0.9))
					Text("RSSI: \(message.rssi)dBm")
						.font(.caption2)
						.foregroundColor(textColor.opacity(0.9))
					Spacer()
					Text(message.timestamp.formatted(date: .omitted, time: .shortened))
						.font(.caption2)
						.foregroundColor(textColor.opacity(0.7))
				}
			} else if isCurrentUser {
				HStack {
					Spacer()
					Text(message.timestamp.formatted(date: .omitted, time: .shortened))
						.font(.caption2)
						.foregroundColor(textColor.opacity(0.7))
				}
			}
		}
		.padding(.vertical, 6)
		.padding(.horizontal, 10)
		.background(backgroundColor)
		.clipShape(
			getMessageBubbleShape(
				cornerRadius: 12,
				isSender: isCurrentUser,
				hasSamePrev: hasSamePrev,
				hasSameNext: hasSameNext
			)
		)
		.background {
			TextField("", text: $tapbackText)
				.keyboardType(.emoji)
				.scrollDismissesKeyboard(.immediately)
				.focused($isTapbackInputFocused)
				.frame(width: 0, height: 0)
				.opacity(0)
				.onChange(of: tapbackText) {
					processTapback()
				}
		}
		.overlay(messageOverlays)
		.contextMenu {
			MessageContextMenuItems(
				message: message,
				tapBackDestination: tapBackDestination,
				isCurrentUser: isCurrentUser,
				isShowingDeleteConfirmation: $isShowingDeleteConfirmation,
				isShowingTapbackInput: Binding(
					get: { isTapbackInputFocused },
					set: { isTapbackInputFocused = $0 }
				),
				onReply: onReply
			)
		}
	}

	@ViewBuilder
	private var messageOverlays: some View {
		// Icons (PKI, Store&Forward, Sensor) as overlays
		if message.pkiEncrypted && message.realACK || !isCurrentUser && message.pkiEncrypted {
			VStack(alignment: .trailing) {
				Spacer()
				HStack {
					Spacer()
					Image(systemName: "lock.circle.fill")
						.symbolRenderingMode(.palette)
						.foregroundStyle(.white, .green)
						.font(.system(size: 20))
						.offset(x: 8, y: 8)
				}
			}
		}
		if message.portNum == Int32(PortNum.storeForwardApp.rawValue) {
			VStack(alignment: .trailing) {
				Spacer()
				HStack {
					Spacer()
					Image(systemName: "envelope.circle.fill")
						.symbolRenderingMode(.palette)
						.foregroundStyle(.white, .gray)
						.font(.system(size: 20))
						.offset(x: 8, y: 8)
				}
			}
		}
		if tapBackDestination.overlaySensorMessage && message.portNum == Int32(PortNum.detectionSensorApp.rawValue) {
			Image(systemName: "sensor.fill")
				.padding()
				.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
				.foregroundStyle(Color.orange)
				.symbolRenderingMode(.multicolor)
				.symbolEffect(.variableColor.reversing.cumulative, options: .repeat(20).speed(3))
				.offset(x: 20, y: -20)
		}
	}

	private func handleURL(_ url: URL) -> OpenURLAction.Result {
		saveChannelLink = nil
		var addChannels = false
		if url.absoluteString.lowercased().contains("meshtastic.org/v/#") {
			// Handle contact URL
			ContactURLHandler.handleContactUrl(url: url, accessoryManager: AccessoryManager.shared)
			return .handled // Prevent default browser opening
		} else if url.absoluteString.lowercased().contains("meshtastic.org/e/") {
			// Handle channel URL
			let components = url.absoluteString.components(separatedBy: "#")
			guard !components.isEmpty, let lastComponent = components.last else {
				Logger.services.error("No valid components found in channel URL: \(url.absoluteString, privacy: .public)")
				return .discarded
			}
			addChannels = Bool(url.query?.contains("add=true") ?? false)
			guard let lastComponent = components.last else {
				Logger.services.error("Channel URL missing fragment component: \(url.absoluteString, privacy: .public)")
				self.saveChannelLink = nil
				return .discarded
			}
			let cs = lastComponent.components(separatedBy: "?").first ?? ""
			self.saveChannelLink = SaveChannelLinkData(data: cs, add: addChannels)
			Logger.services.debug("Add Channel: \(addChannels, privacy: .public)")
			Logger.mesh.debug("Opening Channel Settings URL: \(url.absoluteString, privacy: .public)")
			return .handled // Prevent default browser opening
		}
		return .systemAction // Open other URLs in browser
	}

	private func deleteMessage() {
		context.delete(message)
		do {
			try context.save()
		} catch {
			Logger.data.error("Failed to delete message \(message.messageId, privacy: .public): \(error.localizedDescription, privacy: .public)")
		}
	}

	private func processTapback(emoji: String? = nil) {
		let emojiToSend = emoji ?? tapbackText
		guard !emojiToSend.isEmpty else { return }

		Task {
			do {
				try await accessoryManager.sendMessage(
					message: emojiToSend,
					toUserNum: tapBackDestination.userNum,
					channel: tapBackDestination.channelNum,
					isEmoji: true,
					replyID: message.messageId
				)
				await MainActor.run {
					switch tapBackDestination {
					case let .channel(channel):
						context.refresh(channel, mergeChanges: true)
					case let .user(user):
						context.refresh(user, mergeChanges: true)
					}
				}
			} catch {
				Logger.services.warning("Failed to send tapback.")
			}
		}

		tapbackText = ""
		isTapbackInputFocused = false
	}
}

private extension MessageDestination {
	var overlaySensorMessage: Bool {
		switch self {
		case .user: return false
		case .channel: return true
		}
	}
}
