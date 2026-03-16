// Main chat page - OHClaw on OpenHarmony (Cangjie)
package openclaw.pages

import ohos.base.LengthMetrics
import ohos.component.*
import ohos.router

import openclaw.services.agentCore
import openclaw.services.dbService
import openclaw.services.configService
import openclaw.models.AgentEvent
import openclaw.models.ChatMessage
import openclaw.models.ToolCallRecord
import openclaw.utils.generateId

class DisplayMessage {
    var id: String
    var content: String
    var isFromMe: Bool
    var timestamp: String
    var toolCalls: ?ArrayList<ToolCallRecord>
    var isThinking: Bool

    init(id: String, content: String, isFromMe: Bool, timestamp: String,
         toolCalls: ?ArrayList<ToolCallRecord> = None, isThinking: Bool = false) {
        this.id = id
        this.content = content
        this.isFromMe = isFromMe
        this.timestamp = timestamp
        this.toolCalls = toolCalls
        this.isThinking = isThinking
    }
}

@Entry
@Component
class IndexPage {
    @State var messages: ArrayList<DisplayMessage> = ArrayList<DisplayMessage>()
    @State var inputText: String = ""
    @State var isRunning: Bool = false
    @State var hasApiKey: Bool = false
    @State var currentToolInfo: String = ""
    var chatId: String = "default"
    var scroller: Scroller = Scroller()

    func aboutToAppear() {
        this.refreshState()
    }

    func onPageShow() {
        this.refreshState()
    }

    func refreshState() {
        this.hasApiKey = configService.hasApiKey()
        if (this.hasApiKey) {
            this.loadMessages()
        }
    }

    func loadMessages() {
        let msgs = dbService.getMessages(this.chatId, 100)
        let displayMsgs = ArrayList<DisplayMessage>()
        for (m in msgs) {
            let dm = DisplayMessage(
                id: m.id,
                content: m.content,
                isFromMe: m.isFromMe,
                timestamp: m.timestamp,
                toolCalls: m.toolCalls
            )
            displayMsgs.append(dm)
        }
        this.messages = displayMsgs
        this.scrollToBottom()
    }

    func scrollToBottom() {
        spawn {
            sleep(Duration.millisecond * 100)
            this.scroller.scrollToIndex(this.messages.size - 1)
        }
    }

    func findIndexById(targetId: String): Int64 {
        for (i in 0..this.messages.size) {
            if (this.messages[i].id == targetId) {
                return i
            }
        }
        return -1
    }

    func sendMessage() {
        let text = this.inputText.trim()
        if (text.isEmpty() || this.isRunning) {
            return
        }

        this.inputText = ""
        this.isRunning = true
        this.currentToolInfo = ""

        // Add user message to display
        let userMsg = DisplayMessage(
            id: generateId(),
            content: text,
            isFromMe: true,
            timestamp: DateTime.now().toString() // TODO: toISOString equivalent
        )
        this.messages.append(userMsg)

        // Add thinking indicator
        let thinkingId = generateId()
        let thinkingMsg = DisplayMessage(
            id: thinkingId,
            content: "Thinking...",
            isFromMe: false,
            timestamp: DateTime.now().toString(),
            isThinking: true
        )
        this.messages.append(thinkingMsg)
        this.scrollToBottom()

        // Collect tool calls for this turn
        let toolCalls = ArrayList<ToolCallRecord>()

        agentCore.runAgent(text, this.chatId) { event =>
            match (event) {
                case ToolUse(name, input, result, isError) =>
                    let tc = ToolCallRecord(
                        name: name,
                        input: input,
                        result: result,
                        isError: isError
                    )
                    toolCalls.append(tc)
                    this.currentToolInfo = "Using: ${name}"
                    // Update thinking message
                    let thinkingIdx = this.findIndexById(thinkingId)
                    if (thinkingIdx >= 0) {
                        let existing = this.messages[thinkingIdx]
                        let updated = DisplayMessage(
                            id: existing.id,
                            content: "Using tool: ${name}...",
                            isFromMe: existing.isFromMe,
                            timestamp: existing.timestamp,
                            toolCalls: existing.toolCalls,
                            isThinking: existing.isThinking
                        )
                        this.messages[thinkingIdx] = updated
                    }
                case Text(content) =>
                    // Replace thinking message with actual response
                    let thinkingIdx = this.findIndexById(thinkingId)
                    if (thinkingIdx >= 0) {
                        let tcList: ?ArrayList<ToolCallRecord> = if (toolCalls.size > 0) {
                            toolCalls
                        } else {
                            None
                        }
                        let replacement = DisplayMessage(
                            id: generateId(),
                            content: content,
                            isFromMe: false,
                            timestamp: DateTime.now().toString(),
                            toolCalls: tcList,
                            isThinking: false
                        )
                        this.messages[thinkingIdx] = replacement
                    }
                case Error(msg) =>
                    let thinkingIdx = this.findIndexById(thinkingId)
                    if (thinkingIdx >= 0) {
                        let errMsg = DisplayMessage(
                            id: generateId(),
                            content: "Error: ${msg}",
                            isFromMe: false,
                            timestamp: DateTime.now().toString(),
                            isThinking: false
                        )
                        this.messages[thinkingIdx] = errMsg
                    }
                case Done =>
                    this.isRunning = false
                    this.currentToolInfo = ""
            }
            this.scrollToBottom()
        }

        this.isRunning = false
    }

    func build() {
        Column() {
            // Title bar
            Row() {
                Text("OHClaw")
                    .fontSize(20)
                    .fontWeight(FontWeight.Bold)
                    .fontColor("#FFFFFF")
                    .layoutWeight(1)

                Button("Settings")
                    .fontSize(14)
                    .backgroundColor("#555555")
                    .onClick { evt =>
                        router.pushUrl(RouterOptions("pages/SettingsPage")) // TODO: verify router API
                    }
            }
            .width(100.percent)
            .padding(left: 16, right: 16, top: 12, bottom: 12)
            .backgroundColor("#1a1a2e")

            if (!this.hasApiKey) {
                // No API key configured
                Column() {
                    Text("Welcome to OHClaw")
                        .fontSize(24)
                        .fontWeight(FontWeight.Bold)
                        .margin(bottom: 16)

                    Text("Please configure your DeepSeek API key in Settings to get started.")
                        .fontSize(16)
                        .fontColor("#666666")
                        .textAlign(TextAlign.Center)
                        .margin(bottom: 24)

                    Button("Go to Settings")
                        .fontSize(16)
                        .width(200)
                        .onClick { evt =>
                            router.pushUrl(RouterOptions("pages/SettingsPage")) // TODO: verify router API
                        }
                }
                .width(100.percent)
                .layoutWeight(1)
                .justifyContent(FlexAlign.Center)
                .padding(32)
            } else {
                // Message list
                List(scroller: this.scroller) {
                    ForEach(this.messages, { msg: DisplayMessage =>
                        ListItem() {
                            Column() {
                                // Tool calls display (if any)
                                if (let Some(tcs) <- msg.toolCalls) {
                                    if (tcs.size > 0) {
                                        Column() {
                                            ForEach(tcs, { tc: ToolCallRecord =>
                                                Row() {
                                                    Text("Tool: ${tc.name}")
                                                        .fontSize(12)
                                                        .fontColor("#888888")
                                                }
                                                .width(100.percent)
                                                .padding(4)
                                            })
                                        }
                                        .width(100.percent)
                                        .padding(left: 12, right: 12, top: 4)
                                    }
                                }

                                // Message bubble
                                Row() {
                                    if (msg.isFromMe) {
                                        Blank()
                                    }

                                    Text(msg.content)
                                        .fontSize(15)
                                        .fontColor(if (msg.isFromMe) { "#FFFFFF" } else { "#333333" })
                                        .backgroundColor(if (msg.isFromMe) { "#4A90D9" } else { if (msg.isThinking) { "#E8E8E8" } else { "#F0F0F0" } })
                                        .borderRadius(16)
                                        .padding(left: 14, right: 14, top: 10, bottom: 10)
                                        .constraintSize(maxWidth: "75%")
                                        .wordBreak(WordBreak.BREAK_ALL)

                                    if (!msg.isFromMe) {
                                        Blank()
                                    }
                                }
                                .width(100.percent)
                                .padding(left: 12, right: 12, top: 4, bottom: 4)
                            }
                        }
                    }, { msg: DisplayMessage => msg.id })
                }
                .width(100.percent)
                .layoutWeight(1)
                .backgroundColor("#FAFAFA")

                // Tool activity indicator
                if (this.currentToolInfo.size > 0) {
                    Row() {
                        Text(this.currentToolInfo)
                            .fontSize(12)
                            .fontColor("#888888")
                            .fontStyle(FontStyle.Italic)
                    }
                    .width(100.percent)
                    .padding(left: 16, right: 16, top: 4, bottom: 4)
                    .backgroundColor("#F5F5F5")
                }

                // Input bar
                Row() {
                    TextInput({ text: this.inputText, placeholder: "Message or /command..." })
                        .layoutWeight(1)
                        .height(44)
                        .borderRadius(22)
                        .backgroundColor("#F0F0F0")
                        .padding(left: 16, right: 16)
                        .onChange { value =>
                            this.inputText = value
                        }
                        .onSubmit { =>
                            this.sendMessage()
                        }

                    Button({ type: ButtonType.Circle }) {
                        Text(">")
                            .fontSize(18)
                            .fontColor("#FFFFFF")
                    }
                    .width(44)
                    .height(44)
                    .backgroundColor(if (this.isRunning) { "#CCCCCC" } else { "#4A90D9" })
                    .margin(left: 8)
                    .enabled(!this.isRunning)
                    .onClick { evt =>
                        this.sendMessage()
                    }
                }
                .width(100.percent)
                .padding(left: 12, right: 12, top: 8, bottom: 8)
                .backgroundColor("#FFFFFF")
            }
        }
        .width(100.percent)
        .height(100.percent)
    }
}
