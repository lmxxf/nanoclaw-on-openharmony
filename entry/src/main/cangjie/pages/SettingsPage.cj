// Settings page - API key, model, base URL, MCP, RAG configuration (Cangjie)
package openclaw.pages

import ohos.base.LengthMetrics
import ohos.component.*
import ohos.router

import openclaw.services.configService
import openclaw.services.ApiClient
import openclaw.models.ApiConfig
import openclaw.models.ApiMessage

class McpServerEntry {
    var name: String
    var url: String

    init(name: String, url: String) {
        this.name = name
        this.url = url
    }
}

@Entry
@Component
class SettingsPage {
    @State var apiKey: String = ""
    @State var baseUrl: String = "https://api.deepseek.com/v1"
    @State var model: String = "deepseek-chat"
    @State var siliconFlowApiKey: String = ""
    @State var mcpServerUrl: String = ""
    @State var mcpServerName: String = ""
    @State var statusMessage: String = ""
    @State var isTesting: Bool = false
    @State var isSaving: Bool = false

    func aboutToAppear() {
        this.apiKey = configService.getApiKey()
        this.baseUrl = configService.getBaseUrl()
        this.model = configService.getModel()
        this.siliconFlowApiKey = configService.getSiliconFlowApiKey()

        // Load first MCP server if exists
        let mcpJson = configService.getMcpServers()
        // TODO: JSON.parse equivalent - deserialize mcpJson to ArrayList<McpServerEntry>
        let servers = ArrayList<McpServerEntry>() // TODO: parse mcpJson
        if (servers.size > 0) {
            this.mcpServerName = servers[0].name
            this.mcpServerUrl = servers[0].url
        }
    }

    func saveSettings() {
        this.isSaving = true
        configService.saveApiKey(this.apiKey)
        configService.setBaseUrl(this.baseUrl)
        configService.setModel(this.model)
        configService.setSiliconFlowApiKey(this.siliconFlowApiKey)

        // Save MCP servers
        if (this.mcpServerUrl.size > 0) {
            let name = if (this.mcpServerName.size > 0) { this.mcpServerName } else { "MCP Server" }
            // TODO: JSON.stringify equivalent - serialize servers to JSON string
            let servers = ArrayList<McpServerEntry>()
            servers.append(McpServerEntry(name: name, url: this.mcpServerUrl))
            let serversJson = "[{\"name\":\"${name}\",\"url\":\"${this.mcpServerUrl}\"}]" // TODO: proper JSON serialization
            configService.setMcpServers(serversJson)
        } else {
            configService.setMcpServers("[]")
        }

        this.statusMessage = "Settings saved! Restart app for MCP/RAG changes to take effect."
        this.isSaving = false
        spawn {
            sleep(Duration.millisecond * 800)
            router.back() // TODO: verify router.back() API in Cangjie
        }
    }

    func testConnection() {
        if (this.apiKey.isEmpty()) {
            this.statusMessage = "Please enter an API key first"
            return
        }

        this.isTesting = true
        this.statusMessage = "Testing connection..."

        // TODO: try-catch equivalent error handling
        let config = ApiConfig(
            apiKey: this.apiKey,
            baseUrl: this.baseUrl,
            model: this.model,
            maxTokens: 50,
            temperature: 0.7
        )

        let client = ApiClient(config)
        let testMsg = ApiMessage(role: "user", content: "Say \"hello\" in one word.")
        let messages = ArrayList<ApiMessage>()
        messages.append(testMsg)

        try {
            let response = client.sendMessage(messages)
            let reply = response.choices[0].message.content ?? "(empty)"
            this.statusMessage = "Connection OK! Response: \"${reply}\" (${response.usage.totalTokens} tokens)"
        } catch (e: Exception) {
            this.statusMessage = "Connection failed: ${e.message}"
        }

        this.isTesting = false
    }

    func build() {
        Column() {
            // Title bar
            Row() {
                Button("< Back")
                    .fontSize(14)
                    .backgroundColor(Color.Transparent)
                    .fontColor("#FFFFFF")
                    .onClick { evt =>
                        router.back() // TODO: verify router.back() API in Cangjie
                    }

                Text("Settings")
                    .fontSize(20)
                    .fontWeight(FontWeight.Bold)
                    .fontColor("#FFFFFF")
                    .layoutWeight(1)
                    .textAlign(TextAlign.Center)

                Text("")
                    .width(60)
            }
            .width(100.percent)
            .padding(left: 8, right: 8, top: 12, bottom: 12)
            .backgroundColor("#1a1a2e")

            // Settings form
            Scroll() {
                Column() {
                    // === LLM Section ===
                    Text("LLM Configuration")
                        .fontSize(16)
                        .fontWeight(FontWeight.Bold)
                        .fontColor("#333333")
                        .margin(top: 20, bottom: 4)
                        .width(100.percent)

                    // API Key
                    Text("API Key")
                        .fontSize(14)
                        .fontColor("#666666")
                        .margin(top: 12, bottom: 8)
                        .width(100.percent)

                    TextInput({ text: this.apiKey, placeholder: "sk-..." })
                        .type(InputType.Password)
                        .height(44)
                        .width(100.percent)
                        .borderRadius(8)
                        .backgroundColor("#F0F0F0")
                        .onChange { value =>
                            this.apiKey = value
                        }

                    // Base URL
                    Text("API Base URL")
                        .fontSize(14)
                        .fontColor("#666666")
                        .margin(top: 12, bottom: 8)
                        .width(100.percent)

                    TextInput({ text: this.baseUrl, placeholder: "https://api.deepseek.com/v1" })
                        .height(44)
                        .width(100.percent)
                        .borderRadius(8)
                        .backgroundColor("#F0F0F0")
                        .onChange { value =>
                            this.baseUrl = value
                        }

                    // Model
                    Text("Model")
                        .fontSize(14)
                        .fontColor("#666666")
                        .margin(top: 12, bottom: 8)
                        .width(100.percent)

                    TextInput({ text: this.model, placeholder: "deepseek-chat" })
                        .height(44)
                        .width(100.percent)
                        .borderRadius(8)
                        .backgroundColor("#F0F0F0")
                        .onChange { value =>
                            this.model = value
                        }

                    // Test + Save buttons
                    Row() {
                        Button("Test Connection")
                            .fontSize(14)
                            .backgroundColor("#666666")
                            .layoutWeight(1)
                            .margin(right: 8)
                            .enabled(!this.isTesting)
                            .onClick { evt =>
                                this.testConnection()
                            }

                        Button("Save")
                            .fontSize(14)
                            .backgroundColor("#4A90D9")
                            .layoutWeight(1)
                            .margin(left: 8)
                            .enabled(!this.isSaving)
                            .onClick { evt =>
                                this.saveSettings()
                            }
                    }
                    .width(100.percent)
                    .margin(top: 16)

                    // === RAG Section ===
                    Text("RAG (Vector Retrieval)")
                        .fontSize(16)
                        .fontWeight(FontWeight.Bold)
                        .fontColor("#333333")
                        .margin(top: 28, bottom: 4)
                        .width(100.percent)

                    Text("SiliconFlow API Key (free, for BGE-M3 embeddings)")
                        .fontSize(14)
                        .fontColor("#666666")
                        .margin(top: 12, bottom: 8)
                        .width(100.percent)

                    TextInput({ text: this.siliconFlowApiKey, placeholder: "sk-... (optional)" })
                        .type(InputType.Password)
                        .height(44)
                        .width(100.percent)
                        .borderRadius(8)
                        .backgroundColor("#F0F0F0")
                        .onChange { value =>
                            this.siliconFlowApiKey = value
                        }

                    Text("Leave empty to use keyword-based retrieval instead of vector search.")
                        .fontSize(12)
                        .fontColor("#999999")
                        .margin(top: 4)
                        .width(100.percent)

                    // === MCP Section ===
                    Text("MCP Server")
                        .fontSize(16)
                        .fontWeight(FontWeight.Bold)
                        .fontColor("#333333")
                        .margin(top: 28, bottom: 4)
                        .width(100.percent)

                    Text("Server Name")
                        .fontSize(14)
                        .fontColor("#666666")
                        .margin(top: 12, bottom: 8)
                        .width(100.percent)

                    TextInput({ text: this.mcpServerName, placeholder: "e.g. Amap Maps" })
                        .height(44)
                        .width(100.percent)
                        .borderRadius(8)
                        .backgroundColor("#F0F0F0")
                        .onChange { value =>
                            this.mcpServerName = value
                        }

                    Text("Server URL")
                        .fontSize(14)
                        .fontColor("#666666")
                        .margin(top: 12, bottom: 8)
                        .width(100.percent)

                    TextInput({ text: this.mcpServerUrl, placeholder: "https://mcp.example.com/mcp?key=..." })
                        .height(44)
                        .width(100.percent)
                        .borderRadius(8)
                        .backgroundColor("#F0F0F0")
                        .onChange { value =>
                            this.mcpServerUrl = value
                        }

                    Text("Streamable HTTP MCP servers only. Leave empty to disable.")
                        .fontSize(12)
                        .fontColor("#999999")
                        .margin(top: 4)
                        .width(100.percent)

                    // Status message
                    if (this.statusMessage.size > 0) {
                        Text(this.statusMessage)
                            .fontSize(13)
                            .fontColor(if (this.statusMessage.contains("failed") || this.statusMessage.contains("Please")) { "#CC0000" } else { "#009900" })
                            .margin(top: 16)
                            .width(100.percent)
                            .textAlign(TextAlign.Center)
                    }

                    // Info
                    Text("OHClaw")
                        .fontSize(12)
                        .fontColor("#AAAAAA")
                        .margin(top: 40)

                    Text("AI Agent with ReAct loop, tool use, memory, task scheduling, MCP, and RAG.\nBased on NanoClaw, rewritten in Cangjie for HarmonyOS.")
                        .fontSize(12)
                        .fontColor("#CCCCCC")
                        .margin(top: 8)
                        .textAlign(TextAlign.Center)
                }
                .padding(left: 24, right: 24, bottom: 40)
                .width(100.percent)
            }
            .layoutWeight(1)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor("#FFFFFF")
    }
}
