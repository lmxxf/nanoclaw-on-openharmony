// MCP Client — Streamable HTTP Transport
// Ported from McpClient.ets (ArkTS) to Cangjie
// Standard MCP client for connecting to external MCP Servers
// Protocol: https://modelcontextprotocol.io/specification/2025-03-26/basic/transports

package openclaw.services

import std.collection.*

// TODO: Verify the correct Cangjie import path for HTTP on OpenHarmony.
// ArkTS uses: import { http } from '@kit.NetworkKit'
// Cangjie candidate: import ohos.net.http.*
import ohos.net.http.*

import openclaw.utils.Logger
import openclaw.models.ToolDefinition
import openclaw.models.ToolFunction

// ============================================================
// Types
// ============================================================

public class McpServerConfig {
    var name: String
    var url: String

    public init(name: String, url: String) {
        this.name = name
        this.url = url
    }
}

class McpRemoteTool {
    var name: String
    var description: String
    var inputSchema: HashMap<String, Any>

    public init(name: String, description: String, inputSchema: HashMap<String, Any>) {
        this.name = name
        this.description = description
        this.inputSchema = inputSchema
    }
}

class McpJsonRpcResponse {
    var jsonrpc: String
    var id: ?Int64 = None
    var result: ?HashMap<String, Any> = None
    var error: ?McpJsonRpcError = None

    public init(
        jsonrpc: String,
        id: ?Int64 = None,
        result: ?HashMap<String, Any> = None,
        error: ?McpJsonRpcError = None
    ) {
        this.jsonrpc = jsonrpc
        this.id = id
        this.result = result
        this.error = error
    }
}

class McpJsonRpcError {
    var code: Int64
    var message: String

    public init(code: Int64, message: String) {
        this.code = code
        this.message = message
    }
}

class McpContentItem {
    var type: String
    var text: String

    public init(type: String, text: String) {
        this.type = type
        this.text = text
    }
}

class McpServerState {
    var config: McpServerConfig
    var sessionId: String
    var tools: ArrayList<McpRemoteTool>
    var ready: Bool
    var error: String

    public init(
        config: McpServerConfig,
        sessionId: String,
        tools: ArrayList<McpRemoteTool>,
        ready: Bool,
        error: String
    ) {
        this.config = config
        this.sessionId = sessionId
        this.tools = tools
        this.ready = ready
        this.error = error
    }
}

class PostResult {
    var body: String
    var sessionId: String

    public init(body: String, sessionId: String) {
        this.body = body
        this.sessionId = sessionId
    }
}

// ============================================================
// McpClient
// ============================================================

public class McpClient {
    var servers: ArrayList<McpServerState> = ArrayList<McpServerState>()
    var requestId: Int64 = 0

    public init() {}

    func nextId(): Int64 {
        this.requestId++
        return this.requestId
    }

    // --------------------------------------------------------
    // Public API
    // --------------------------------------------------------

    public func initAll(configs: ArrayList<McpServerConfig>): Unit {
        this.servers = ArrayList<McpServerState>()

        // Spawn parallel init for each server, collect futures
        let futures = ArrayList<Future<Unit>>()
        for (cfg in configs) {
            let f = spawn {
                this.initServer(cfg)
            }
            futures.append(f)
        }
        // Wait for all to complete
        for (f in futures) {
            f.get()
        }

        // Count ready servers
        var readyCount: Int64 = 0
        for (s in this.servers) {
            if (s.ready) {
                readyCount++
            }
        }
        Logger.info("[McpClient] initAll done: ${readyCount}/${this.servers.size} servers ready")
    }

    public func getAllRemoteToolsAsOpenAi(): ArrayList<ToolDefinition> {
        let result = ArrayList<ToolDefinition>()
        for (server in this.servers) {
            if (!server.ready) {
                continue
            }
            for (tool in server.tools) {
                let fn = ToolFunction(
                    name: tool.name,
                    description: tool.description + " [via " + server.config.name + "]",
                    parameters: tool.inputSchema
                )
                let def = ToolDefinition(
                    type: "function",
                    function_: fn
                )
                result.append(def)
            }
        }
        return result
    }

    public func buildToolRouteMap(): HashMap<String, Int64> {
        let map = HashMap<String, Int64>()
        var i: Int64 = 0
        for (server in this.servers) {
            if (server.ready) {
                for (tool in server.tools) {
                    if (!map.contains(tool.name)) {
                        map.put(tool.name, i)
                    }
                }
            }
            i++
        }
        return map
    }

    public func callTool(serverIndex: Int64, toolName: String, argsJson: String): String {
        if (serverIndex < 0 || serverIndex >= this.servers.size) {
            return "Invalid server index: ${serverIndex}"
        }
        let server = this.servers[serverIndex]
        if (!server.ready) {
            return "MCP Server unavailable: ${server.config.name}"
        }

        // TODO: Replace with proper JSON parsing (std.json or third-party)
        // var args: HashMap<String, Any> = JSON.parse(argsJson)
        let args = HashMap<String, Any>()
        // TODO: parse argsJson into args HashMap

        try {
            let result = this.callToolInner(server, toolName, args)
            return result
        } catch (e: Exception) {
            // Session may have expired, retry after re-init
            Logger.info("[McpClient] callTool failed, retrying after re-init: ${server.config.name}")
            try {
                this.initServer(server.config)
                let newServer = this.servers[this.servers.size - 1]
                if (newServer.ready) {
                    this.servers[serverIndex] = newServer
                    this.servers.remove(this.servers.size - 1)
                    return this.callToolInner(this.servers[serverIndex], toolName, args)
                }
            } catch (e2: Exception) {
                // retry also failed
            }
            return "Remote tool call failed: ${e}"
        }
    }

    public func getReadyServerCount(): Int64 {
        var count: Int64 = 0
        for (s in this.servers) {
            if (s.ready) {
                count++
            }
        }
        return count
    }

    // --------------------------------------------------------
    // Internal
    // --------------------------------------------------------

    func callToolInner(server: McpServerState, toolName: String, args: HashMap<String, Any>): String {
        let id = this.nextId()
        // TODO: Replace with proper JSON serialization (std.json)
        // Build JSON-RPC request: {"jsonrpc":"2.0","id":N,"method":"tools/call","params":{"name":"...","arguments":{...}}}
        let argsStr = "{}" // TODO: serialize args HashMap to JSON string
        let body = "{\"jsonrpc\":\"2.0\",\"id\":${id},\"method\":\"tools/call\",\"params\":{\"name\":\"${toolName}\",\"arguments\":${argsStr}}}"

        let responseStr = this.postJsonRpc(server.config.url, server.sessionId, body)
        let response = this.parseJsonRpcResponse(responseStr)

        match (response.error) {
            case Some(err) => return "Tool error: ${err.message}"
            case None => ()
        }

        match (response.result) {
            case Some(resultMap) =>
                // TODO: extract content items from resultMap properly with JSON lib
                // Original: callResult['content'] as McpContentItem[]
                // For now return stringified result
                return resultMap.toString() // TODO: proper JSON stringify
            case None => return "No result returned"
        }
    }

    func initServer(config: McpServerConfig): Unit {
        let state = McpServerState(
            config: config,
            sessionId: "",
            tools: ArrayList<McpRemoteTool>(),
            ready: false,
            error: ""
        )

        try {
            Logger.info("[McpClient] Initializing server: ${config.name} at ${config.url}")

            // Step 1: initialize
            let initId = this.nextId()
            // TODO: Replace with proper JSON serialization (std.json)
            let initBody = "{\"jsonrpc\":\"2.0\",\"id\":${initId},\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-03-26\",\"capabilities\":{},\"clientInfo\":{\"name\":\"OHClaw\",\"version\":\"1.0.0\"}}}"

            let initResult = this.postJsonRpcWithHeaders(config.url, "", initBody)
            state.sessionId = initResult.sessionId

            let initResponse = this.parseJsonRpcResponse(initResult.body)
            match (initResponse.error) {
                case Some(err) => throw Exception("initialize failed: ${err.message}")
                case None => ()
            }

            Logger.info("[McpClient] Server initialized: ${config.name}, sessionId: ${state.sessionId}")

            // Step 2: notifications/initialized
            let notifyBody = "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}"
            this.postJsonRpc(config.url, state.sessionId, notifyBody)

            // Step 3: tools/list
            let toolsId = this.nextId()
            let toolsBody = "{\"jsonrpc\":\"2.0\",\"id\":${toolsId},\"method\":\"tools/list\"}"

            let toolsResponseStr = this.postJsonRpc(config.url, state.sessionId, toolsBody)
            let toolsResponse = this.parseJsonRpcResponse(toolsResponseStr)

            match (toolsResponse.error) {
                case Some(err) => throw Exception("tools/list failed: ${err.message}")
                case None => ()
            }

            match (toolsResponse.result) {
                case Some(toolsResult) =>
                    // TODO: parse tools array from toolsResult HashMap using JSON lib
                    // Original: toolsResult['tools'] as McpRemoteTool[]
                    ()
                case None => ()
            }

            state.ready = true
            Logger.info("[McpClient] Server ready: ${config.name}, tools: ${state.tools.size}")

            for (tool in state.tools) {
                Logger.info("[McpClient]   - ${tool.name}: ${tool.description}")
            }

        } catch (e: Exception) {
            state.error = "${e}"
            state.ready = false
            Logger.error("[McpClient] Failed to init server ${config.name}: ${state.error}")
        }

        this.servers.append(state)
    }

    // --------------------------------------------------------
    // HTTP layer
    // --------------------------------------------------------

    func postJsonRpc(url: String, sessionId: String, bodyStr: String): String {
        let result = this.postJsonRpcWithHeaders(url, sessionId, bodyStr)
        return result.body
    }

    func postJsonRpcWithHeaders(url: String, sessionId: String, bodyStr: String): PostResult {
        let headers = HashMap<String, String>()
        headers.put("Content-Type", "application/json")
        headers.put("Accept", "application/json, text/event-stream")
        if (sessionId.size > 0) {
            headers.put("Mcp-Session-Id", sessionId)
        }

        // TODO: substring may need different API; using safe truncation
        let logBody = if (bodyStr.size > 150) { bodyStr[0..150] } else { bodyStr }  // TODO: verify slice syntax
        Logger.info("[McpClient] POST ${url} body: ${logBody}")

        // TODO: Verify http.createHttp() API in Cangjie OpenHarmony SDK.
        // ArkTS: const httpRequest = http.createHttp()
        let httpRequest = http.createHttp()
        try {
            // TODO: Verify request API signature in Cangjie.
            // ArkTS: httpRequest.request(url, { method, header, extraData, readTimeout, connectTimeout, expectDataType })
            let response = httpRequest.request(url, HttpRequestOptions(
                method: RequestMethod.POST,
                header: headers,
                extraData: bodyStr,
                readTimeout: 15000,
                connectTimeout: 10000,
                expectDataType: HttpDataType.STRING
            ))

            let responseBody: String = match (response.result) {
                case Some(r) => r as String
                case None => ""
            }
            // TODO: Verify how to access response headers in Cangjie HTTP API
            let responseHeaders = response.header as HashMap<String, String>

            var extractedSessionId: String = ""
            for ((key, val) in responseHeaders) {
                if (key.toLower() == "mcp-session-id") {
                    extractedSessionId = val
                    break
                }
            }

            let logResp = if (responseBody.size > 200) { responseBody[0..200] } else { responseBody }  // TODO: verify slice syntax
            Logger.info("[McpClient] Response (${response.responseCode}): ${logResp}")

            httpRequest.destroy()
            return PostResult(body: responseBody, sessionId: extractedSessionId)
        } catch (e: Exception) {
            httpRequest.destroy()
            throw e
        }
    }

    func parseJsonRpcResponse(responseStr: String): McpJsonRpcResponse {
        var jsonStr = responseStr.trimAscii()  // TODO: verify trim method name

        // SSE compatibility: extract data: line
        if (jsonStr.startsWith("data:") || jsonStr.startsWith("event:") || jsonStr.startsWith("id:")) {
            let lines = jsonStr.split("\n")
            for (line in lines) {
                if (line.startsWith("data:")) {
                    let dataContent = line[5..line.size].trimAscii()  // TODO: verify slice + trim
                    if (dataContent.size > 0 && dataContent != "[DONE]") {
                        jsonStr = dataContent
                        break
                    }
                }
            }
        }

        if (jsonStr.size == 0) {
            return McpJsonRpcResponse(jsonrpc: "2.0")
        }

        try {
            // TODO: Replace with proper JSON parsing (std.json)
            // Original: JSON.parse(jsonStr) as McpJsonRpcResponse
            // For now return a placeholder — real impl needs JSON library
            return McpJsonRpcResponse(jsonrpc: "2.0") // TODO: parse jsonStr
        } catch (e: Exception) {
            let logStr = if (jsonStr.size > 200) { jsonStr[0..200] } else { jsonStr }  // TODO: verify slice syntax
            Logger.error("[McpClient] Failed to parse response: ${logStr}")
            return McpJsonRpcResponse(
                jsonrpc: "2.0",
                error: McpJsonRpcError(code: -1, message: "JSON parse error")
            )
        }
    }
}
