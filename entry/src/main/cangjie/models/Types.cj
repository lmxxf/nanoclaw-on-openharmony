// Data classes for OpenClaw on OpenHarmony
// Ported from NanoClaw types.ts + DeepSeek API types
// ArkTS interface -> Cangjie public class

package openclaw.models

import std.collection.*

// ===== Chat & Messages =====

public class ChatMessage {
    var id: String
    var chatId: String
    var sender: String
    var senderName: String
    var content: String
    var timestamp: String
    var isFromMe: Bool
    var toolCalls: ?ArrayList<ToolCallRecord> = None

    public init(
        id: String,
        chatId: String,
        sender: String,
        senderName: String,
        content: String,
        timestamp: String,
        isFromMe: Bool,
        toolCalls: ?ArrayList<ToolCallRecord> = None
    ) {
        this.id = id
        this.chatId = chatId
        this.sender = sender
        this.senderName = senderName
        this.content = content
        this.timestamp = timestamp
        this.isFromMe = isFromMe
        this.toolCalls = toolCalls
    }
}

public class ChatConversation {
    var id: String
    var name: String
    var lastMessageTime: String
    var lastMessagePreview: String

    public init(
        id: String,
        name: String,
        lastMessageTime: String,
        lastMessagePreview: String
    ) {
        this.id = id
        this.name = name
        this.lastMessageTime = lastMessageTime
        this.lastMessagePreview = lastMessagePreview
    }
}

// ===== Agent Tool Use =====

public class ToolDefinition {
    var type: String  // always "function"
    var function_: ToolFunction

    public init(type: String, function_: ToolFunction) {
        this.type = type
        this.function_ = function_
    }
}

public class ToolFunction {
    var name: String
    var description: String
    var parameters: HashMap<String, Any>

    public init(
        name: String,
        description: String,
        parameters: HashMap<String, Any>
    ) {
        this.name = name
        this.description = description
        this.parameters = parameters
    }
}

public class ToolCall {
    var id: String
    var type: String  // always "function"
    var function_: ToolCallFunction

    public init(id: String, type: String, function_: ToolCallFunction) {
        this.id = id
        this.type = type
        this.function_ = function_
    }
}

public class ToolCallFunction {
    var name: String
    var arguments: String  // JSON string

    public init(name: String, arguments: String) {
        this.name = name
        this.arguments = arguments
    }
}

public class ToolResult {
    var toolCallId: String
    var content: String
    var isError: Bool

    public init(toolCallId: String, content: String, isError: Bool) {
        this.toolCallId = toolCallId
        this.content = content
        this.isError = isError
    }
}

public class ToolCallRecord {
    var name: String
    var input: String
    var result: String
    var isError: Bool

    public init(name: String, input: String, result: String, isError: Bool) {
        this.name = name
        this.input = input
        this.result = result
        this.isError = isError
    }
}

// ===== DeepSeek API (OpenAI-compatible) =====

public class ApiConfig {
    var apiKey: String
    var baseUrl: String
    var model: String
    var maxTokens: Int64
    var temperature: Float64

    public init(
        apiKey: String,
        baseUrl: String,
        model: String,
        maxTokens: Int64,
        temperature: Float64
    ) {
        this.apiKey = apiKey
        this.baseUrl = baseUrl
        this.model = model
        this.maxTokens = maxTokens
        this.temperature = temperature
    }
}

public class ApiMessage {
    var role: String           // "system" | "user" | "assistant" | "tool"
    var content: ?String = None
    var toolCalls: ?ArrayList<ToolCall> = None
    var toolCallId: ?String = None

    public init(
        role: String,
        content: ?String = None,
        toolCalls: ?ArrayList<ToolCall> = None,
        toolCallId: ?String = None
    ) {
        this.role = role
        this.content = content
        this.toolCalls = toolCalls
        this.toolCallId = toolCallId
    }
}

public class ApiResponse {
    var id: String
    var choices: ArrayList<ApiChoice>
    var usage: ApiUsage

    public init(id: String, choices: ArrayList<ApiChoice>, usage: ApiUsage) {
        this.id = id
        this.choices = choices
        this.usage = usage
    }
}

public class ApiChoice {
    var index: Int64
    var message: ApiMessage
    var finishReason: String

    public init(index: Int64, message: ApiMessage, finishReason: String) {
        this.index = index
        this.message = message
        this.finishReason = finishReason
    }
}

public class ApiUsage {
    var promptTokens: Int64
    var completionTokens: Int64
    var totalTokens: Int64

    public init(promptTokens: Int64, completionTokens: Int64, totalTokens: Int64) {
        this.promptTokens = promptTokens
        this.completionTokens = completionTokens
        this.totalTokens = totalTokens
    }
}

// ===== Scheduled Tasks =====

public class ScheduledTask {
    var id: String
    var chatId: String
    var prompt: String
    var scheduleType: String     // "cron" | "interval" | "once"
    var scheduleValue: String
    var nextRun: ?String = None
    var lastRun: ?String = None
    var lastResult: ?String = None
    var status: String           // "active" | "paused" | "completed"
    var createdAt: String

    public init(
        id: String,
        chatId: String,
        prompt: String,
        scheduleType: String,
        scheduleValue: String,
        nextRun: ?String = None,
        lastRun: ?String = None,
        lastResult: ?String = None,
        status: String,
        createdAt: String
    ) {
        this.id = id
        this.chatId = chatId
        this.prompt = prompt
        this.scheduleType = scheduleType
        this.scheduleValue = scheduleValue
        this.nextRun = nextRun
        this.lastRun = lastRun
        this.lastResult = lastResult
        this.status = status
        this.createdAt = createdAt
    }
}

public class TaskRunLog {
    var taskId: String
    var runAt: String
    var durationMs: Int64
    var status: String           // "success" | "error"
    var result: ?String = None
    var error: ?String = None

    public init(
        taskId: String,
        runAt: String,
        durationMs: Int64,
        status: String,
        result: ?String = None,
        error: ?String = None
    ) {
        this.taskId = taskId
        this.runAt = runAt
        this.durationMs = durationMs
        this.status = status
        this.result = result
        this.error = error
    }
}

// ===== Agent Events (for UI streaming) =====
// Original ArkTS used a union type:
//   type AgentEvent = AgentTextEvent | AgentToolUseEvent | AgentErrorEvent | AgentDoneEvent
// In Cangjie we model this as an enum (algebraic data type).

public enum AgentEvent {
    | Text(String)
    | ToolUse(name: String, input: String, result: String, isError: Bool)
    | Error(String)
    | Done
}
