// AgentCore — The ReAct loop with MCP + RAG
// Ported from AgentCore.ets (ArkTS) to Cangjie
// Direct HTTP API calls to DeepSeek with tool_use support

package openclaw.services

import std.collection.*

// TODO: Verify the correct Cangjie import path for UIAbilityContext.
// ArkTS uses: import { common } from '@kit.AbilityKit'
import ohos.ability.common.*

// TODO: Verify the correct Cangjie import for TextDecoder / byte-to-string conversion.
// ArkTS uses: import { util } from '@kit.ArkTS'
// import ohos.util.*

import openclaw.utils.Logger
import openclaw.utils.generateId
import openclaw.models.*

import openclaw.tools.{registerFileTools, initFileTools}
import openclaw.tools.{registerMemoryTools, initMemoryTools}
import openclaw.tools.registerWebTools
import openclaw.tools.{registerTaskTools, setTaskChatId}

let MAX_ITERATIONS: Int64 = 15
let CONTEXT_WINDOW: Int64 = 50

let SYSTEM_PROMPT: String = "You are a helpful AI assistant running on an OpenHarmony device.\n\
You have access to tools for file operations, web access, memory management, and task scheduling.\n\
\n\
Key capabilities:\n\
- Read and write files in the app sandbox\n\
- Search the web and fetch web pages\n\
- Save and retrieve persistent memory notes (markdown files that survive across conversations)\n\
- Schedule recurring or one-time tasks\n\
\n\
Memory guidelines:\n\
- At the start of a conversation, use memory_list and memory_read to recall previous notes.\n\
- When the user shares preferences, important facts, or says \"remember this\", use memory_write to save it.\n\
- Keep memory notes organized: one topic per file, update existing files rather than creating duplicates.\n\
\n\
When using tools, think step by step about what you need to do.\n\
Always respond in the language the user uses.\n\
Be concise and helpful."

// ============================================================
// Internal data classes (ArkTS interface -> Cangjie class)
// ============================================================

class ScoredText {
    var text: String
    var score: Float64

    public init(text: String, score: Float64) {
        this.text = text
        this.score = score
    }
}

// Knowledge base chunk (loaded from rawfile)
class KbDoc {
    var id: String
    var file: String
    var title: String
    var keywords: ArrayList<String>

    public init(id: String, file: String, title: String, keywords: ArrayList<String>) {
        this.id = id
        this.file = file
        this.title = title
        this.keywords = keywords
    }
}

class KbIndex {
    var documents: ArrayList<KbDoc>

    public init(documents: ArrayList<KbDoc>) {
        this.documents = documents
    }
}

// Skill (slash command) types
class SkillDefinition {
    var name: String
    var command: String
    var description: String
    var prompt: String

    public init(name: String, command: String, description: String, prompt: String) {
        this.name = name
        this.command = command
        this.description = description
        this.prompt = prompt
    }
}

class SkillIndexEntry {
    var file: String

    public init(file: String) {
        this.file = file
    }
}

class SkillIndex {
    var skills: ArrayList<SkillIndexEntry>

    public init(skills: ArrayList<SkillIndexEntry>) {
        this.skills = skills
    }
}

// ============================================================
// AgentCore
// ============================================================

public class AgentCore {
    var apiClient: ?ApiClient = None
    var toolRegistry: ToolRegistry = ToolRegistry()
    var initialized: Bool = false

    // MCP
    var mcpClient: McpClient = McpClient()
    var remoteToolRouteMap: HashMap<String, Int64> = HashMap<String, Int64>()

    // RAG
    var vectorRagService: VectorRagService = VectorRagService()
    var knowledgeChunks: ArrayList<KbChunkInput> = ArrayList<KbChunkInput>()

    // Skills
    var skills: ArrayList<SkillDefinition> = ArrayList<SkillDefinition>()

    // Context for RAG init
    var appContext: ?UIAbilityContext = None

    public init() {}

    public func init_(filesDir: String, context: ?UIAbilityContext = None): Unit {
        if (this.initialized) {
            return
        }

        match (context) {
            case Some(ctx) => this.appContext = ctx
            case None => ()
        }

        // Initialize tool dependencies
        initFileTools(filesDir)
        initMemoryTools(filesDir)

        // Register all local tools
        registerFileTools(this.toolRegistry)
        registerMemoryTools(this.toolRegistry)
        registerWebTools(this.toolRegistry)
        registerTaskTools(this.toolRegistry)

        this.initialized = true
        Logger.info("AgentCore initialized")

        // Async init MCP + RAG (non-blocking)
        spawn {
            this.initMcpAndRag()
        }
    }

    func initMcpAndRag(): Unit {
        try {
            this.initMcp()
        } catch (e: Exception) {
            Logger.error("MCP init failed: ${e}")
        }
        try {
            this.initRag()
        } catch (e: Exception) {
            Logger.error("RAG init failed: ${e}")
        }
        try {
            this.loadSkills()
        } catch (e: Exception) {
            Logger.error("Skills load failed: ${e}")
        }
    }

    func initMcp(): Unit {
        let mcpJson = configService.getMcpServers()
        var configs = ArrayList<McpServerConfig>()
        try {
            // TODO: JSON.parse equivalent in Cangjie — parse mcpJson into ArrayList<McpServerConfig>
            // configs = JSON.parse(mcpJson) as ArrayList<McpServerConfig>
            // For now, if mcpJson is empty or "[]", skip.
            if (mcpJson.isEmpty() || mcpJson == "[]") {
                return
            }
            // TODO: Implement actual JSON deserialization here.
            return
        } catch (_e: Exception) {
            return
        }

        if (configs.size == 0) {
            Logger.info("No MCP servers configured")
            return
        }

        Logger.info("Initializing ${configs.size} MCP server(s)...")
        this.mcpClient.initAll(configs)
        this.remoteToolRouteMap = this.mcpClient.buildToolRouteMap()
        Logger.info("MCP ready: ${this.mcpClient.getReadyServerCount()} server(s), ${this.remoteToolRouteMap.size} remote tool(s)")
    }

    func initRag(): Unit {
        match (this.appContext) {
            case None =>
                Logger.info("No app context, skip RAG init")
                return
            case Some(_) => ()
        }

        // Load knowledge base from rawfile
        this.loadKnowledgeBase()

        if (this.knowledgeChunks.size == 0) {
            Logger.info("No knowledge chunks, skip RAG init")
            return
        }

        let sfApiKey = configService.getSiliconFlowApiKey()
        let sfApiUrl = configService.getSiliconFlowApiUrl()
        let embModel = configService.getEmbeddingModel()

        let ragConfig = VectorRagConfig(
            apiKey: sfApiKey,
            apiUrl: sfApiUrl,
            model: embModel
        )

        // appContext is guaranteed Some here
        let ctx = match (this.appContext) {
            case Some(c) => c
            case None => return
        }

        this.vectorRagService.init_(ctx, ragConfig)

        // Build index in background
        if (this.vectorRagService.getStatus() != "fallback") {
            spawn {
                try {
                    let ok = this.vectorRagService.buildIndex(this.knowledgeChunks)
                    Logger.info("RAG index build result: ${ok}")
                } catch (e: Exception) {
                    Logger.error("RAG index build error: ${e}")
                }
            }
        }
    }

    func loadKnowledgeBase(): Unit {
        let ctx = match (this.appContext) {
            case Some(c) => c
            case None => return
        }

        try {
            let resourceManager = ctx.resourceManager
            // TODO: Verify resourceManager.getRawFileContent API in Cangjie.
            // ArkTS: const indexBytes = await resourceManager.getRawFileContent('knowledge/kb_index.json')
            let indexBytes: Array<UInt8> = resourceManager.getRawFileContent("knowledge/kb_index.json")
            let indexStr = this.uint8ArrayToString(indexBytes)
            // TODO: JSON.parse → parse indexStr into KbIndex
            // let kbIndex = JSON.parse(indexStr) as KbIndex
            // Placeholder: parse kbIndex from indexStr
            let kbIndex = KbIndex(documents: ArrayList<KbDoc>())
            // TODO: Implement actual JSON deserialization for KbIndex.

            let chunks = ArrayList<KbChunkInput>()
            for (doc in kbIndex.documents) {
                try {
                    let fileBytes: Array<UInt8> = resourceManager.getRawFileContent(doc.file)
                    let text = this.uint8ArrayToString(fileBytes)

                    // Split into paragraphs as chunks
                    // ArkTS: text.split('\n\n').filter(p => p.trim().length > 0)
                    let rawParts = text.split("\n\n")
                    for (part in rawParts) {
                        let trimmed = part.trim()
                        if (trimmed.size > 0) {
                            let kws = ArrayList<String>()
                            for (kw in doc.keywords) {
                                kws.append(kw)
                            }
                            let chunk = KbChunkInput(
                                docId: doc.id,
                                text: trimmed,
                                keywords: kws
                            )
                            chunks.append(chunk)
                        }
                    }
                } catch (_e: Exception) {
                    Logger.error("Failed to load knowledge file: ${doc.file}")
                }
            }

            this.knowledgeChunks = chunks
            Logger.info("Loaded ${chunks.size} knowledge chunks from ${kbIndex.documents.size} documents")
        } catch (e: Exception) {
            Logger.error("Failed to load knowledge base index: ${e}")
        }
    }

    func loadSkills(): Unit {
        let ctx = match (this.appContext) {
            case Some(c) => c
            case None => return
        }

        try {
            let resourceManager = ctx.resourceManager
            let indexBytes: Array<UInt8> = resourceManager.getRawFileContent("skills/skills_index.json")
            let indexStr = this.uint8ArrayToString(indexBytes)
            // TODO: JSON.parse → parse indexStr into SkillIndex
            // let skillIndex = JSON.parse(indexStr) as SkillIndex
            let skillIndex = SkillIndex(skills: ArrayList<SkillIndexEntry>())
            // TODO: Implement actual JSON deserialization for SkillIndex.

            let loaded = ArrayList<SkillDefinition>()
            for (entry in skillIndex.skills) {
                try {
                    let fileBytes: Array<UInt8> = resourceManager.getRawFileContent(entry.file)
                    let fileStr = this.uint8ArrayToString(fileBytes)
                    // TODO: JSON.parse → parse fileStr into SkillDefinition
                    // let skill = JSON.parse(fileStr) as SkillDefinition
                    let skill = SkillDefinition(name: "", command: "", description: "", prompt: "")
                    // TODO: Implement actual JSON deserialization for SkillDefinition.
                    loaded.append(skill)
                    Logger.info("Loaded skill: ${skill.command} — ${skill.description}")
                } catch (_e: Exception) {
                    Logger.error("Failed to load skill file: ${entry.file}")
                }
            }

            this.skills = loaded
            Logger.info("Loaded ${loaded.size} skills")
        } catch (e: Exception) {
            Logger.error("Failed to load skills index: ${e}")
        }
    }

    // Try to match a slash command, returns the expanded prompt or None
    func matchSkill(userMessage: String): ?String {
        let trimmed = userMessage.trim()
        if (!trimmed.startsWith("/")) {
            return None
        }

        // Parse: /command rest of input
        let spaceIdx = trimmed.indexOf(" ")
        var command: String
        var input: String
        if (spaceIdx == -1) {
            command = trimmed
            input = ""
        } else {
            command = trimmed.substring(0, spaceIdx)
            input = trimmed.substring(spaceIdx + 1).trim()
        }

        // Special: /help
        if (command == "/help") {
            return None  // handled separately in runAgent
        }

        // Match skill
        for (skill in this.skills) {
            if (skill.command == command) {
                // Replace {{input}} in prompt template
                // TODO: Verify .replace() semantics in Cangjie String.
                let expanded = skill.prompt.replace("{{input}}", input)
                return expanded
            }
        }

        return None  // no match
    }

    func getHelpText(): String {
        if (this.skills.size == 0) {
            return "No skills available."
        }
        var help = "Available commands:\n"
        for (skill in this.skills) {
            help += "  ${skill.command} — ${skill.description}\n"
        }
        help += "  /help — Show this help"
        return help
    }

    func uint8ArrayToString(arr: Array<UInt8>): String {
        // TODO: Verify byte-to-string conversion in Cangjie.
        // ArkTS: new util.TextDecoder('utf-8').decodeWithStream(arr)
        // Cangjie candidate: String.fromUtf8(arr) or similar.
        return String.fromUtf8(arr)
    }

    func ensureApiClient(): ApiClient {
        let apiKey = configService.getApiKey()
        if (apiKey.isEmpty()) {
            throw Exception("API key not configured. Go to Settings to set it up.")
        }

        let config = ApiConfig(
            apiKey: apiKey,
            baseUrl: configService.getBaseUrl(),
            model: configService.getModel(),
            maxTokens: configService.getMaxTokens(),
            temperature: configService.getTemperature()
        )

        match (this.apiClient) {
            case Some(client) =>
                client.updateConfig(config)
            case None =>
                this.apiClient = ApiClient(config)
        }

        // apiClient is guaranteed Some here
        return match (this.apiClient) {
            case Some(c) => c
            case None => throw Exception("Unreachable: apiClient should be set")
        }
    }

    // Build system prompt with RAG context
    func buildSystemPrompt(userMessage: String): String {
        var prompt = SYSTEM_PROMPT

        // Try vector RAG retrieval
        if (this.vectorRagService.isReady()) {
            try {
                let ragResults = this.vectorRagService.retrieveByVector(userMessage, 3)
                if (ragResults.size > 0) {
                    prompt += "\n\nRelevant knowledge base context:\n"
                    for (chunk in ragResults) {
                        prompt += "---\n${chunk}\n"
                    }
                    prompt += "---\nUse the above context to help answer the user's question if relevant."
                    return prompt
                }
            } catch (e: Exception) {
                Logger.error("Vector RAG retrieval failed: ${e}")
            }
        }

        // Fallback: keyword matching
        if (this.knowledgeChunks.size > 0) {
            let relevant = this.keywordRetrieve(userMessage, 3)
            if (relevant.size > 0) {
                prompt += "\n\nRelevant knowledge base context:\n"
                for (chunk in relevant) {
                    prompt += "---\n${chunk}\n"
                }
                prompt += "---\nUse the above context to help answer the user's question if relevant."
            }
        }

        return prompt
    }

    func keywordRetrieve(query: String, topK: Int64): ArrayList<String> {
        // TODO: Verify .toLower() or .toLowercase() in Cangjie String API.
        let queryLower = query.toLower()
        let scored = ArrayList<ScoredText>()

        for (chunk in this.knowledgeChunks) {
            var score: Float64 = 0.0
            for (kw in chunk.keywords) {
                if (queryLower.contains(kw.toLower())) {
                    score += 1.0
                }
            }
            // Also check if query words appear in chunk text
            // ArkTS: queryLower.split(/\s+/) → manual whitespace split
            let words = splitByWhitespace(queryLower)
            for (word in words) {
                if (word.size >= 2 && chunk.text.toLower().contains(word)) {
                    score += 0.5
                }
            }
            if (score > 0.0) {
                let item = ScoredText(text: chunk.text, score: score)
                scored.append(item)
            }
        }

        // Sort descending by score
        scored.sortBy { a, b => if (a.score > b.score) { -1 } else if (a.score < b.score) { 1 } else { 0 } }

        // Take top K and extract text
        let result = ArrayList<String>()
        let limit = if (topK < scored.size) { topK } else { scored.size }
        for (i in 0..limit) {
            result.append(scored[i].text)
        }
        return result
    }

    // Check if a tool name is local (registered in ToolRegistry)
    func isLocalTool(name: String): Bool {
        let localTools = this.toolRegistry.getToolDefinitions()
        for (t in localTools) {
            if (t.function_.name == name) {
                return true
            }
        }
        return false
    }

    public func runAgent(
        userMessage: String,
        chatId: String,
        onEvent: (AgentEvent) -> Unit
    ): Unit {
        try {
            let client = this.ensureApiClient()
            setTaskChatId(chatId)

            // Skill interception: /help returns help text directly
            if (userMessage.trim() == "/help") {
                let helpText = this.getHelpText()
                onEvent(AgentEvent.Text(helpText))
                onEvent(AgentEvent.Done)
                return
            }

            // Skill interception: /command → expand prompt template
            let skillPrompt = this.matchSkill(userMessage)
            let effectiveMessage = match (skillPrompt) {
                case Some(sp) => sp
                case None => userMessage
            }

            // Ensure chat exists
            dbService.ensureChat(chatId, "Chat")

            // Store user message (original, not expanded)
            // TODO: new Date().toISOString() → proper time API in Cangjie
            let nowTimestamp = "TODO_TIMESTAMP"
            let userMsg = ChatMessage(
                id: generateId(),
                chatId: chatId,
                sender: "user",
                senderName: "User",
                content: userMessage,
                timestamp: nowTimestamp,
                isFromMe: true
            )
            dbService.storeMessage(userMsg)

            // Load conversation history
            let history = dbService.getMessages(chatId, CONTEXT_WINDOW)

            // Build system prompt with RAG (use effective message for RAG retrieval)
            let systemPrompt = this.buildSystemPrompt(effectiveMessage)
            let sysMsg = ApiMessage(role: "system", content: systemPrompt)
            let apiMessages = ArrayList<ApiMessage>()
            apiMessages.append(sysMsg)

            // Add history (replace last user message with effectiveMessage if skill was matched)
            let historySize = history.size
            for (i in 0..historySize) {
                let msg = history[i]
                if (msg.isFromMe) {
                    // If this is the last message and a skill was matched, use expanded prompt
                    let isLast = (i == historySize - 1)
                    let content = if (isLast && skillPrompt != None) { effectiveMessage } else { msg.content }
                    let uMsg = ApiMessage(role: "user", content: content)
                    apiMessages.append(uMsg)
                } else {
                    let aMsg = ApiMessage(role: "assistant", content: msg.content)
                    apiMessages.append(aMsg)
                }
            }

            // Merge local + remote tools
            let localTools = this.toolRegistry.getToolDefinitions()
            let remoteTools = this.mcpClient.getAllRemoteToolsAsOpenAi()
            let allTools = ArrayList<ToolDefinition>()
            for (lt in localTools) {
                allTools.append(lt)
            }
            for (rt in remoteTools) {
                allTools.append(rt)
            }

            // ReAct loop
            var iterations: Int64 = 0
            let allToolRecords = ArrayList<ToolCallRecord>()

            while (iterations < MAX_ITERATIONS) {
                iterations += 1
                Logger.info("ReAct iteration ${iterations}/${MAX_ITERATIONS}")

                let response = client.sendMessage(apiMessages, allTools)
                let choice = response.choices[0]
                let assistantMessage = choice.message

                Logger.info("finish_reason: ${choice.finishReason}, tokens: ${response.usage.totalTokens}")

                // Check if model wants to call tools
                let hasToolCalls = match (assistantMessage.toolCalls) {
                    case Some(tc) => tc.size > 0
                    case None => false
                }

                if (choice.finishReason == "tool_calls" && hasToolCalls) {
                    let assistApiMsg = ApiMessage(
                        role: "assistant",
                        content: assistantMessage.content,
                        toolCalls: assistantMessage.toolCalls
                    )
                    apiMessages.append(assistApiMsg)

                    // Execute each tool call
                    let toolCalls = match (assistantMessage.toolCalls) {
                        case Some(tc) => tc
                        case None => ArrayList<ToolCall>()  // unreachable
                    }

                    for (toolCall in toolCalls) {
                        let toolName = toolCall.function_.name
                        Logger.info("Tool call: ${toolName}")

                        var result: ToolResult

                        if (this.isLocalTool(toolName)) {
                            // Local tool
                            result = this.toolRegistry.executeTool(
                                toolName,
                                toolCall.function_.arguments,
                                toolCall.id
                            )
                        } else if (this.remoteToolRouteMap.contains(toolName)) {
                            // Remote MCP tool
                            let serverIdx = this.remoteToolRouteMap.getOrThrow(toolName)
                            let mcpResult = this.mcpClient.callTool(serverIdx, toolName, toolCall.function_.arguments)
                            result = ToolResult(
                                toolCallId: toolCall.id,
                                content: mcpResult,
                                isError: false
                            )
                        } else {
                            result = ToolResult(
                                toolCallId: toolCall.id,
                                content: "Error: unknown tool \"${toolName}\"",
                                isError: true
                            )
                        }

                        // Report tool use to UI
                        onEvent(AgentEvent.ToolUse(
                            name: toolName,
                            input: toolCall.function_.arguments,
                            result: result.content,
                            isError: result.isError
                        ))

                        // Record for storage
                        let record = ToolCallRecord(
                            name: toolName,
                            input: toolCall.function_.arguments,
                            result: result.content,
                            isError: result.isError
                        )
                        allToolRecords.append(record)

                        // Append tool result to history
                        let toolMsg = ApiMessage(
                            role: "tool",
                            content: result.content,
                            toolCallId: toolCall.id
                        )
                        apiMessages.append(toolMsg)
                    }

                    continue
                }

                // Model is done
                let textContent = match (assistantMessage.content) {
                    case Some(c) => c
                    case None => ""
                }

                if (textContent.size > 0) {
                    onEvent(AgentEvent.Text(textContent))
                }

                // TODO: new Date().toISOString() → proper time API in Cangjie
                let doneTimestamp = "TODO_TIMESTAMP"
                let toolCallsOpt: ?ArrayList<ToolCallRecord> = if (allToolRecords.size > 0) {
                    allToolRecords
                } else {
                    None
                }
                let assistantMsg = ChatMessage(
                    id: generateId(),
                    chatId: chatId,
                    sender: "assistant",
                    senderName: "Assistant",
                    content: textContent,
                    timestamp: doneTimestamp,
                    isFromMe: false,
                    toolCalls: toolCallsOpt
                )
                dbService.storeMessage(assistantMsg)

                onEvent(AgentEvent.Done)
                return
            }

            // Hit max iterations
            let maxIterMsg = "[Reached maximum ${MAX_ITERATIONS} tool call iterations]"
            onEvent(AgentEvent.Text(maxIterMsg))

            // TODO: new Date().toISOString() → proper time API in Cangjie
            let overflowTimestamp = "TODO_TIMESTAMP"
            let overflowToolCalls: ?ArrayList<ToolCallRecord> = if (allToolRecords.size > 0) {
                allToolRecords
            } else {
                None
            }
            let overflowMsg = ChatMessage(
                id: generateId(),
                chatId: chatId,
                sender: "assistant",
                senderName: "Assistant",
                content: maxIterMsg,
                timestamp: overflowTimestamp,
                isFromMe: false,
                toolCalls: overflowToolCalls
            )
            dbService.storeMessage(overflowMsg)

            onEvent(AgentEvent.Done)

        } catch (e: Exception) {
            let errorMsg = "${e}"
            Logger.error("Agent error: ${errorMsg}")
            onEvent(AgentEvent.Error(errorMsg))
        }
    }
}

// Helper: split a string by whitespace (replaces .split(/\s+/))
func splitByWhitespace(text: String): ArrayList<String> {
    let result = ArrayList<String>()
    var current = ""
    for (ch in text) {
        if (ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r') {
            if (current.size > 0) {
                result.append(current)
                current = ""
            }
        } else {
            current += "${ch}"
        }
    }
    if (current.size > 0) {
        result.append(current)
    }
    return result
}

// Singleton
public let agentCore = AgentCore()
