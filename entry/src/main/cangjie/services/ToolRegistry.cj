// ToolRegistry for OpenClaw on OpenHarmony
// Ported from ToolRegistry.ets (ArkTS) to Cangjie
// Manages registration and execution of agent tools (function calling).

package openclaw.services

import std.collection.*
import openclaw.models.*
import openclaw.utils.Logger

// TODO: Verify that std.json or equivalent is available for JSON parsing in Cangjie.
// ArkTS used JSON.parse(); Cangjie may use std.json or a third-party library.
import std.json.*

// Cangjie function type replacing ArkTS:
//   type ToolExecutor = (input: Record<string, Object>) => Promise<string>
// Synchronous in Cangjie -- no async/await needed.
public type ToolExecutor = (HashMap<String, Any>) -> String

public class RegisteredTool {
    var definition: ToolDefinition
    var executor: ToolExecutor

    public init(definition: ToolDefinition, executor: ToolExecutor) {
        this.definition = definition
        this.executor = executor
    }
}

public class ToolRegistry {
    var tools: HashMap<String, RegisteredTool> = HashMap<String, RegisteredTool>()

    public init() {}

    public func registerTool(
        name: String,
        description: String,
        parameters: HashMap<String, Any>,
        executor: ToolExecutor
    ): Unit {
        let fn = ToolFunction(name: name, description: description, parameters: parameters)
        let def = ToolDefinition(type: "function", function_: fn)
        let registered = RegisteredTool(definition: def, executor: executor)
        this.tools[name] = registered
        Logger.info("Tool registered: ${name}")
    }

    public func getToolDefinitions(): ArrayList<ToolDefinition> {
        let defs = ArrayList<ToolDefinition>()
        for ((_, tool) in this.tools) {
            defs.append(tool.definition)
        }
        return defs
    }

    public func executeTool(name: String, inputJson: String, toolCallId: String): ToolResult {
        let toolOpt = this.tools.get(name)
        match (toolOpt) {
            case None =>
                Logger.warn("Unknown tool: ${name}")
                return ToolResult(
                    toolCallId: toolCallId,
                    content: "Error: unknown tool \"${name}\"",
                    isError: true
                )
            case Some(tool) =>
                try {
                    // TODO: Confirm JSON parsing API in Cangjie.
                    // Need to parse inputJson (String) into HashMap<String, Any>.
                    // Placeholder: assumes a parseJsonToMap helper or std.json API.
                    let input = parseJsonToMap(inputJson)
                    Logger.info("Executing tool: ${name}")
                    let resultStr = tool.executor(input)
                    return ToolResult(
                        toolCallId: toolCallId,
                        content: resultStr,
                        isError: false
                    )
                } catch (e: Exception) {
                    // TODO: Confirm exception message access in Cangjie (e.message or e.toString()).
                    let errorMsg = e.toString()
                    Logger.error("Tool ${name} failed: ${errorMsg}")
                    return ToolResult(
                        toolCallId: toolCallId,
                        content: "Error: ${errorMsg}",
                        isError: true
                    )
                }
        }
    }
}

// TODO: Implement proper JSON string -> HashMap<String, Any> parsing.
// This is a placeholder that depends on the available JSON library in Cangjie.
// Candidates: std.json.JsonValue.fromStr(), or a manual parser.
func parseJsonToMap(jsonStr: String): HashMap<String, Any> {
    let map = HashMap<String, Any>()
    // Placeholder: parse jsonStr and populate map.
    // Example with std.json (hypothetical API):
    //   let jsonVal = JsonValue.fromStr(jsonStr)
    //   for ((k, v) in jsonVal.asObject()) {
    //       map[k] = v
    //   }
    return map
}
