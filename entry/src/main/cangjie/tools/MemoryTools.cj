// Memory tools - read/write persistent markdown notes
// Ported from MemoryTools.ets (ArkTS) to Cangjie

package openclaw.tools

import std.collection.*
import openclaw.services.ToolRegistry
import openclaw.utils.Logger

// TODO: Verify the correct Cangjie import for file I/O on OpenHarmony.
// ArkTS used: import { fileIo } from '@kit.CoreFileKit'
import ohos.file.fs.*

var memoryDir: String = ""

public func initMemoryTools(filesDir: String): Unit {
    memoryDir = "${filesDir}/memory"
    try {
        fileIo.mkdirSync(memoryDir, true)
    } catch (_e: Exception) {
        // already exists
    }
}

// Replace characters that are not [a-zA-Z0-9_-] with '_'
// ArkTS: name.replace(/[^a-zA-Z0-9_-]/g, '_')
// TODO: Consider using std.regex.Regex once verified for Cangjie.
func sanitizeName(name: String): String {
    var result = ""
    for (ch in name) {
        if ((ch >= 'a' && ch <= 'z') ||
            (ch >= 'A' && ch <= 'Z') ||
            (ch >= '0' && ch <= '9') ||
            ch == '_' || ch == '-') {
            result = result + ch.toString()
        } else {
            result = result + "_"
        }
    }
    return result
}

func memoryRead(input: HashMap<String, Any>): String {
    let nameOpt = input.get("name")
    match (nameOpt) {
        case None => return "Error: name is required"
        case Some(v) =>
            let name = v as String
            let safeName = sanitizeName(name)
            let path = "${memoryDir}/${safeName}.md"
            try {
                let content = fileIo.readTextSync(path)
                return content
            } catch (_e: Exception) {
                return "Memory \"${name}\" not found"
            }
    }
}

func memoryWrite(input: HashMap<String, Any>): String {
    let nameOpt = input.get("name")
    let contentOpt = input.get("content")
    match (nameOpt) {
        case None => return "Error: name is required"
        case Some(nv) =>
            let name = nv as String
            match (contentOpt) {
                case None => return "Error: content is required"
                case Some(cv) =>
                    let content = cv as String
                    let safeName = sanitizeName(name)
                    let path = "${memoryDir}/${safeName}.md"
                    try {
                        // TODO: Verify OpenMode flags in Cangjie.
                        let file = fileIo.openSync(path,
                            fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC)
                        fileIo.writeSync(file.fd, content)
                        fileIo.closeSync(file)
                        return "Memory \"${name}\" saved (${content.size} bytes)"
                    } catch (e: Exception) {
                        return "Error saving memory: ${e.toString()}"
                    }
            }
    }
}

func memoryList(_input: HashMap<String, Any>): String {
    try {
        let entries = fileIo.listFileSync(memoryDir)

        // Filter for .md files (replaces: entries.filter(e => e.endsWith('.md')))
        var mdFiles = ArrayList<String>()
        for (entry in entries) {
            if (entry.endsWith(".md")) {
                mdFiles.append(entry)
            }
        }

        if (mdFiles.size == 0) {
            return "No memory files found"
        }

        // Build output lines (replaces: mdFiles.map(f => { ... }))
        var lines = ArrayList<String>()
        for (f in mdFiles) {
            // Remove ".md" extension to get the display name
            let name = f[..f.size - 3]
            try {
                let stat = fileIo.statSync("${memoryDir}/${f}")
                lines.append("  - ${name} (${stat.size} bytes)")
            } catch (_e: Exception) {
                lines.append("  - ${name}")
            }
        }

        // Join lines with newline (replaces: lines.join('\n'))
        var result = "Memory files:\n"
        for (i in 0..lines.size) {
            if (i > 0) {
                result = result + "\n"
            }
            result = result + lines[i]
        }
        return result
    } catch (_e: Exception) {
        return "No memory files found"
    }
}

public func registerMemoryTools(registry: ToolRegistry): Unit {
    // memory_read schema
    // TODO: Confirm JSON parsing or direct HashMap construction for schemas in Cangjie.
    let memReadSchema = HashMap<String, Any>()
    let memReadProps = HashMap<String, Any>()
    let nameProp = HashMap<String, Any>()
    nameProp["type"] = "string"
    nameProp["description"] = "Memory name (without .md extension)"
    memReadProps["name"] = nameProp
    memReadSchema["type"] = "object"
    memReadSchema["properties"] = memReadProps
    let memReadRequired = ArrayList<String>()
    memReadRequired.append("name")
    memReadSchema["required"] = memReadRequired

    registry.registerTool(
        "memory_read",
        "Read a persistent memory note by name. Memory files are markdown documents that persist across conversations.",
        memReadSchema,
        memoryRead
    )

    // memory_write schema
    let memWriteSchema = HashMap<String, Any>()
    let memWriteProps = HashMap<String, Any>()
    let nameProp2 = HashMap<String, Any>()
    nameProp2["type"] = "string"
    nameProp2["description"] = "Memory name (without .md extension)"
    let contentProp = HashMap<String, Any>()
    contentProp["type"] = "string"
    contentProp["description"] = "Markdown content to save"
    memWriteProps["name"] = nameProp2
    memWriteProps["content"] = contentProp
    memWriteSchema["type"] = "object"
    memWriteSchema["properties"] = memWriteProps
    let memWriteRequired = ArrayList<String>()
    memWriteRequired.append("name")
    memWriteRequired.append("content")
    memWriteSchema["required"] = memWriteRequired

    registry.registerTool(
        "memory_write",
        "Write or update a persistent memory note. Use this to remember important information across conversations.",
        memWriteSchema,
        memoryWrite
    )

    // memory_list schema
    let memListSchema = HashMap<String, Any>()
    let memListProps = HashMap<String, Any>()
    memListSchema["type"] = "object"
    memListSchema["properties"] = memListProps

    registry.registerTool(
        "memory_list",
        "List all saved memory files.",
        memListSchema,
        memoryList
    )

    Logger.info("Memory tools registered")
}
