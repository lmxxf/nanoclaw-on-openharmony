// DeepSeek API client (OpenAI-compatible format)
// Ported from ApiClient.ets (ArkTS) to Cangjie
// Uses ohos.net.http for HTTP requests

package openclaw.services

// TODO: Verify the correct Cangjie import path for HTTP on OpenHarmony.
// ArkTS uses: import { http } from '@kit.NetworkKit'
// Cangjie candidate: import ohos.net.http.*
import ohos.net.http.*

import std.collection.*
import std.time.*

// TODO: Verify JSON serialization/deserialization API in Cangjie.
// ArkTS uses: JSON.stringify / JSON.parse
// Cangjie candidate: import std.json.*
// import std.json.*

import openclaw.utils.Logger
import openclaw.models.ApiConfig
import openclaw.models.ApiMessage
import openclaw.models.ApiResponse
import openclaw.models.ApiChoice
import openclaw.models.ApiUsage
import openclaw.models.ToolDefinition
import openclaw.models.ToolCall
import openclaw.models.ToolCallFunction

// ===== Internal request/response data classes =====
// ArkTS interface -> Cangjie class with init constructor

class ApiRequestBody {
    var model: String
    var messages: ArrayList<ApiRequestMessage>
    var tools: ?ArrayList<ApiRequestTool> = None
    var max_tokens: Int64
    var temperature: Float64
    var stream: Bool

    public init(
        model: String,
        messages: ArrayList<ApiRequestMessage>,
        max_tokens: Int64,
        temperature: Float64,
        stream: Bool,
        tools: ?ArrayList<ApiRequestTool> = None
    ) {
        this.model = model
        this.messages = messages
        this.max_tokens = max_tokens
        this.temperature = temperature
        this.stream = stream
        this.tools = tools
    }
}

class ApiRequestMessage {
    var role: String
    var content: ?String = None
    var tool_calls: ?ArrayList<ApiRequestToolCall> = None
    var tool_call_id: ?String = None

    public init(
        role: String,
        content: ?String = None,
        tool_calls: ?ArrayList<ApiRequestToolCall> = None,
        tool_call_id: ?String = None
    ) {
        this.role = role
        this.content = content
        this.tool_calls = tool_calls
        this.tool_call_id = tool_call_id
    }
}

class ApiRequestToolCall {
    var id: String
    var type: String
    var function_: ApiRequestFunction

    public init(id: String, type: String, function_: ApiRequestFunction) {
        this.id = id
        this.type = type
        this.function_ = function_
    }
}

class ApiRequestFunction {
    var name: String
    var arguments: String

    public init(name: String, arguments: String) {
        this.name = name
        this.arguments = arguments
    }
}

class ApiRequestTool {
    var type: String
    var function_: ApiRequestToolFunction

    public init(type: String, function_: ApiRequestToolFunction) {
        this.type = type
        this.function_ = function_
    }
}

class ApiRequestToolFunction {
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

class ApiResponseBody {
    var id: String
    var choices: ArrayList<ApiResponseChoice>
    var usage: ApiResponseUsage
    var error: ?ApiResponseError = None

    public init(
        id: String,
        choices: ArrayList<ApiResponseChoice>,
        usage: ApiResponseUsage,
        error: ?ApiResponseError = None
    ) {
        this.id = id
        this.choices = choices
        this.usage = usage
        this.error = error
    }
}

class ApiResponseChoice {
    var index: Int64
    var message: ApiResponseMessage
    var finish_reason: String

    public init(index: Int64, message: ApiResponseMessage, finish_reason: String) {
        this.index = index
        this.message = message
        this.finish_reason = finish_reason
    }
}

class ApiResponseMessage {
    var role: String
    var content: ?String = None
    var tool_calls: ?ArrayList<ApiResponseToolCall> = None

    public init(
        role: String,
        content: ?String = None,
        tool_calls: ?ArrayList<ApiResponseToolCall> = None
    ) {
        this.role = role
        this.content = content
        this.tool_calls = tool_calls
    }
}

class ApiResponseToolCall {
    var id: String
    var type: String
    var function_: ApiResponseFunction

    public init(id: String, type: String, function_: ApiResponseFunction) {
        this.id = id
        this.type = type
        this.function_ = function_
    }
}

class ApiResponseFunction {
    var name: String
    var arguments: String

    public init(name: String, arguments: String) {
        this.name = name
        this.arguments = arguments
    }
}

class ApiResponseUsage {
    var prompt_tokens: Int64
    var completion_tokens: Int64
    var total_tokens: Int64

    public init(prompt_tokens: Int64, completion_tokens: Int64, total_tokens: Int64) {
        this.prompt_tokens = prompt_tokens
        this.completion_tokens = completion_tokens
        this.total_tokens = total_tokens
    }
}

class ApiResponseError {
    var message: String
    var type: String

    public init(message: String, type: String) {
        this.message = message
        this.type = type
    }
}

// ===== ApiClient =====

public class ApiClient {
    var config: ApiConfig

    public init(config: ApiConfig) {
        this.config = config
    }

    public func updateConfig(config: ApiConfig): Unit {
        this.config = config
    }

    // Synchronous sendMessage — Cangjie uses lightweight threads,
    // so blocking here is fine (no async/await needed).
    public func sendMessage(
        messages: ArrayList<ApiMessage>,
        tools: ?ArrayList<ToolDefinition> = None
    ): ApiResponse {
        let url = "${this.config.baseUrl}/chat/completions"

        // Convert messages to API format (snake_case)
        let apiMessages = ArrayList<ApiRequestMessage>()
        for (m in messages) {
            let msg = ApiRequestMessage(role: m.role)
            msg.content = m.content

            // Convert toolCalls if present
            match (m.toolCalls) {
                case Some(tcSource) where tcSource.size > 0 =>
                    let tcList = ArrayList<ApiRequestToolCall>()
                    for (tc in tcSource) {
                        let fn = ApiRequestFunction(
                            name: tc.function_.name,
                            arguments: tc.function_.arguments
                        )
                        let reqTc = ApiRequestToolCall(
                            id: tc.id,
                            type: tc.type,
                            function_: fn
                        )
                        tcList.append(reqTc)
                    }
                    msg.tool_calls = Some(tcList)
                case _ => ()
            }

            msg.tool_call_id = m.toolCallId
            apiMessages.append(msg)
        }

        let body = ApiRequestBody(
            model: this.config.model,
            messages: apiMessages,
            max_tokens: this.config.maxTokens,
            temperature: this.config.temperature,
            stream: false
        )

        // Attach tools if provided
        match (tools) {
            case Some(toolDefs) where toolDefs.size > 0 =>
                let toolList = ArrayList<ApiRequestTool>()
                for (t in toolDefs) {
                    let fn = ApiRequestToolFunction(
                        name: t.function_.name,
                        description: t.function_.description,
                        parameters: t.function_.parameters
                    )
                    let reqTool = ApiRequestTool(
                        type: t.type,
                        function_: fn
                    )
                    toolList.append(reqTool)
                }
                body.tools = Some(toolList)
            case _ => ()
        }

        // TODO: Confirm http.createHttp() API in Cangjie OpenHarmony SDK.
        let httpRequest = http.createHttp()
        var retries: Int64 = 0
        let maxRetries: Int64 = 3

        while (retries <= maxRetries) {
            try {
                let toolCount: Int64 = match (tools) {
                    case Some(t) => t.size
                    case None => 0
                }
                Logger.info("API request: model=${this.config.model}, messages=${messages.size}, tools=${toolCount}")

                // TODO: JSON.stringify(body) — replace with std.json serialization.
                let bodyJson = jsonStringify(body)

                // TODO: Confirm httpRequest.request() signature in Cangjie.
                let response = httpRequest.request(url, HttpRequestOptions(
                    method: RequestMethod.POST,
                    header: HashMap<String, String>([
                        ("Content-Type", "application/json"),
                        ("Authorization", "Bearer ${this.config.apiKey}")
                    ]),
                    extraData: bodyJson,
                    connectTimeout: 30000,
                    readTimeout: 120000
                ))

                let responseCode = response.responseCode

                if (responseCode == 429) {
                    retries++
                    if (retries > maxRetries) {
                        throw Exception("Rate limited: too many requests")
                    }
                    let waitMs = pow2(retries) * 1000
                    Logger.warn("Rate limited, retrying in ${waitMs}ms (attempt ${retries}/${maxRetries})")
                    sleep(Duration.millisecond * waitMs)
                    continue
                }

                if (responseCode != 200) {
                    let errorBody = response.result as String
                    throw Exception("API error ${responseCode}: ${errorBody}")
                }

                // TODO: JSON.parse — replace with std.json deserialization.
                let result = jsonParse(response.result as String)

                match (result.error) {
                    case Some(err) =>
                        throw Exception("API error: ${err.message}")
                    case None => ()
                }

                httpRequest.destroy()

                return this.parseResponse(result)
            } catch (e: Exception) {
                if (retries >= maxRetries) {
                    httpRequest.destroy()
                    throw e
                }
                retries++
                Logger.warn("API request failed, retrying (attempt ${retries}/${maxRetries}): ${e.message}")
                let waitMs = pow2(retries) * 1000
                sleep(Duration.millisecond * waitMs)
            }
        }

        httpRequest.destroy()
        throw Exception("API request failed after max retries")
    }

    func parseResponse(body: ApiResponseBody): ApiResponse {
        let choice = body.choices[0]
        let message = choice.message

        var toolCalls: ?ArrayList<ToolCall> = None
        match (message.tool_calls) {
            case Some(tcSource) where tcSource.size > 0 =>
                let tcList = ArrayList<ToolCall>()
                for (tc in tcSource) {
                    let fn = ToolCallFunction(
                        name: tc.function_.name,
                        arguments: tc.function_.arguments
                    )
                    let toolCall = ToolCall(
                        id: tc.id,
                        type: "function",
                        function_: fn
                    )
                    tcList.append(toolCall)
                }
                toolCalls = Some(tcList)
            case _ => ()
        }

        let apiMessage = ApiMessage(
            role: message.role,
            content: message.content,
            toolCalls: toolCalls
        )

        let apiChoice = ApiChoice(
            index: choice.index,
            message: apiMessage,
            finishReason: choice.finish_reason
        )

        let apiUsage = ApiUsage(
            promptTokens: body.usage.prompt_tokens,
            completionTokens: body.usage.completion_tokens,
            totalTokens: body.usage.total_tokens
        )

        let choices = ArrayList<ApiChoice>()
        choices.append(apiChoice)

        let apiResponse = ApiResponse(
            id: body.id,
            choices: choices,
            usage: apiUsage
        )

        return apiResponse
    }
}

// ===== Helper functions =====

// Simple integer power-of-2 calculation (replaces Math.pow(2, n))
func pow2(n: Int64): Int64 {
    var result: Int64 = 1
    for (_ in 0..n) {
        result = result * 2
    }
    return result
}

// TODO: Implement proper JSON serialization using std.json.
// This is a placeholder — the actual implementation must serialize
// ApiRequestBody and all nested types to a JSON string.
func jsonStringify(body: ApiRequestBody): String {
    // TODO: Replace with real std.json serialization.
    // Example: JsonValue.fromObject(body).toJsonString()
    throw Exception("jsonStringify not yet implemented — use std.json")
}

// TODO: Implement proper JSON deserialization using std.json.
// This is a placeholder — the actual implementation must parse
// the response JSON string into an ApiResponseBody instance.
func jsonParse(json: String): ApiResponseBody {
    // TODO: Replace with real std.json deserialization.
    // Example: let jv = JsonValue.parse(json); ApiResponseBody.fromJson(jv)
    throw Exception("jsonParse not yet implemented — use std.json")
}
