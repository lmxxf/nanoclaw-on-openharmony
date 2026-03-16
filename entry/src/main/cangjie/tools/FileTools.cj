// File system tools for the agent
// Restricted to app sandbox (context.filesDir)
// Ported from FileTools.ets (ArkTS) to Cangjie

package openclaw.tools

import std.collection.*
import openclaw.services.ToolRegistry
import openclaw.utils.Logger

// TODO: Verify the correct Cangjie import for file I/O on OpenHarmony.
// ArkTS used: import { fileIo } from '@kit.CoreFileKit'
// Cangjie may use: import ohos.file.fs.* or similar.
import ohos.file.fs.*

var basePath: String = ""

public func initFileTools(filesDir: String): Unit {
    basePath = filesDir
}

// Security: prevent path traversal by removing ".." sequences
func sanitizePath(path: String): String {
    // Remove all occurrences of "../" and ".."
    // TODO: Consider using std.regex.Regex for this once available.
    var result = path
    // Remove "../" patterns
    var prev = ""
    while (prev != result) {
        prev = result
        let idx = result.indexOf("../")
        if (idx >= 0) {
            result = result[..idx] + result[(idx + 3)..]
        }
    }
    // Remove remaining ".." patterns
    prev = ""
    while (prev != result) {
        prev = result
        let idx = result.indexOf("..")
        if (idx >= 0) {
            result = result[..idx] + result[(idx + 2)..]
        }
    }
    return result
}

func resolvePath(path: String): String {
    let normalized = sanitizePath(path)
    if (normalized.startsWith("/")) {
        return "${basePath}${normalized}"
    }
    return "${basePath}/${normalized}"
}

func fileRead(input: HashMap<String, Any>): String {
    let pathOpt = input.get("path")
    match (pathOpt) {
        case None => return "Error: path is required"
        case Some(v) =>
            let path = v as String
            let fullPath = resolvePath(path)
            try {
                // TODO: Verify fileIo / fs API names in Cangjie for OpenHarmony.
                let stat = fileIo.statSync(fullPath)
                if (stat.isDirectory()) {
                    return "Error: ${path} is a directory, use file_list instead"
                }
                let content = fileIo.readTextSync(fullPath)
                return content
            } catch (e: Exception) {
                return "Error reading file: ${e.toString()}"
            }
    }
}

func fileWrite(input: HashMap<String, Any>): String {
    let pathOpt = input.get("path")
    let contentOpt = input.get("content")
    match (pathOpt) {
        case None => return "Error: path is required"
        case Some(pv) =>
            let path = pv as String
            match (contentOpt) {
                case None => return "Error: content is required"
                case Some(cv) =>
                    let content = cv as String
                    let fullPath = resolvePath(path)
                    try {
                        // Ensure parent directory exists
                        let lastSlash = fullPath.lastIndexOf("/")
                        if (lastSlash > 0) {
                            let dir = fullPath[..lastSlash]
                            try {
                                fileIo.mkdirSync(dir, true)
                            } catch (_e: Exception) {
                                // directory may already exist
                            }
                        }

                        // TODO: Verify OpenMode flags in Cangjie.
                        let file = fileIo.openSync(fullPath,
                            fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC)
                        fileIo.writeSync(file.fd, content)
                        fileIo.closeSync(file)

                        return "File written: ${path} (${content.size} bytes)"
                    } catch (e: Exception) {
                        return "Error writing file: ${e.toString()}"
                    }
            }
    }
}

func fileList(input: HashMap<String, Any>): String {
    let dirOpt = input.get("directory")
    let directory = match (dirOpt) {
        case Some(v) => v as String
        case None => "/"
    }

    let fullPath = resolvePath(directory)
    try {
        // TODO: Verify listFileSync API in Cangjie for OpenHarmony.
        let entries = fileIo.listFileSync(fullPath)
        if (entries.size == 0) {
            return "Directory ${directory} is empty"
        }

        var lines = ArrayList<String>()
        for (entry in entries) {
            let entryPath = "${fullPath}/${entry}"
            try {
                let stat = fileIo.statSync(entryPath)
                let entryType = if (stat.isDirectory()) { "DIR" } else { "FILE" }
                let sizeStr = if (stat.isDirectory()) { "" } else { " (${stat.size} bytes)" }
                lines.append("  ${entryType}  ${entry}${sizeStr}")
            } catch (_e: Exception) {
                lines.append("  ???  ${entry}")
            }
        }

        // Join lines with newline
        var result = "Contents of ${directory}:\n"
        for (i in 0..lines.size) {
            if (i > 0) {
                result = result + "\n"
            }
            result = result + lines[i]
        }
        return result
    } catch (e: Exception) {
        return "Error listing directory: ${e.toString()}"
    }
}

public func registerFileTools(registry: ToolRegistry): Unit {
    // file_read schema
    // TODO: Confirm JSON parsing or direct HashMap construction for schemas in Cangjie.
    let fileReadSchema = HashMap<String, Any>()
    let fileReadProps = HashMap<String, Any>()
    let pathProp = HashMap<String, Any>()
    pathProp["type"] = "string"
    pathProp["description"] = "File path relative to app sandbox root"
    fileReadProps["path"] = pathProp
    fileReadSchema["type"] = "object"
    fileReadSchema["properties"] = fileReadProps
    let fileReadRequired = ArrayList<String>()
    fileReadRequired.append("path")
    fileReadSchema["required"] = fileReadRequired

    registry.registerTool(
        "file_read",
        "Read the contents of a file from the app sandbox. Returns the text content.",
        fileReadSchema,
        fileRead
    )

    // file_write schema
    let fileWriteSchema = HashMap<String, Any>()
    let fileWriteProps = HashMap<String, Any>()
    let pathProp2 = HashMap<String, Any>()
    pathProp2["type"] = "string"
    pathProp2["description"] = "File path relative to app sandbox root"
    let contentProp = HashMap<String, Any>()
    contentProp["type"] = "string"
    contentProp["description"] = "Content to write"
    fileWriteProps["path"] = pathProp2
    fileWriteProps["content"] = contentProp
    fileWriteSchema["type"] = "object"
    fileWriteSchema["properties"] = fileWriteProps
    let fileWriteRequired = ArrayList<String>()
    fileWriteRequired.append("path")
    fileWriteRequired.append("content")
    fileWriteSchema["required"] = fileWriteRequired

    registry.registerTool(
        "file_write",
        "Write content to a file in the app sandbox. Creates parent directories if needed.",
        fileWriteSchema,
        fileWrite
    )

    // file_list schema
    let fileListSchema = HashMap<String, Any>()
    let fileListProps = HashMap<String, Any>()
    let dirProp = HashMap<String, Any>()
    dirProp["type"] = "string"
    dirProp["description"] = "Directory path relative to sandbox root. Default: /"
    fileListProps["directory"] = dirProp
    fileListSchema["type"] = "object"
    fileListSchema["properties"] = fileListProps

    registry.registerTool(
        "file_list",
        "List files and directories in the app sandbox.",
        fileListSchema,
        fileList
    )

    Logger.info("File tools registered")
}
