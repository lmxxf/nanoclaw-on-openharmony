// SQLite data layer for OpenClaw on OpenHarmony
// Ported from DatabaseService.ets (ArkTS) to Cangjie
// Original: NanoClaw db.ts -> DatabaseService.ets -> DatabaseService.cj

package openclaw.services

import std.collection.*

// TODO: Verify the correct Cangjie import paths for OpenHarmony RDB and Ability APIs.
// ArkTS originals:
//   import { relationalStore } from '@kit.ArkData'
//   import { common } from '@kit.AbilityKit'
// Cangjie equivalents are provisional:
import ohos.data.relationalStore.*
import ohos.ability.common.*

import openclaw.models.*
import openclaw.utils.Logger

let DB_NAME: String = "nanoclaw.db"

// TODO: Verify StoreConfig construction in Cangjie RDB API.
// ArkTS: { name: DB_NAME, securityLevel: relationalStore.SecurityLevel.S1 }
let STORE_CONFIG = StoreConfig(name: DB_NAME, securityLevel: SecurityLevel.S1)

let CREATE_SCHEMA: String = """
  CREATE TABLE IF NOT EXISTS chats (
    id TEXT PRIMARY KEY,
    name TEXT,
    last_message_time TEXT,
    last_message_preview TEXT
  );

  CREATE TABLE IF NOT EXISTS messages (
    id TEXT PRIMARY KEY,
    chat_id TEXT,
    sender TEXT,
    sender_name TEXT,
    content TEXT,
    timestamp TEXT,
    is_from_me INTEGER,
    tool_calls TEXT,
    FOREIGN KEY (chat_id) REFERENCES chats(id)
  );
  CREATE INDEX IF NOT EXISTS idx_msg_timestamp ON messages(timestamp);
  CREATE INDEX IF NOT EXISTS idx_msg_chat ON messages(chat_id);

  CREATE TABLE IF NOT EXISTS scheduled_tasks (
    id TEXT PRIMARY KEY,
    chat_id TEXT NOT NULL,
    prompt TEXT NOT NULL,
    schedule_type TEXT NOT NULL,
    schedule_value TEXT NOT NULL,
    next_run TEXT,
    last_run TEXT,
    last_result TEXT,
    status TEXT DEFAULT 'active',
    created_at TEXT NOT NULL
  );
  CREATE INDEX IF NOT EXISTS idx_task_next_run ON scheduled_tasks(next_run);
  CREATE INDEX IF NOT EXISTS idx_task_status ON scheduled_tasks(status);

  CREATE TABLE IF NOT EXISTS task_run_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    task_id TEXT NOT NULL,
    run_at TEXT NOT NULL,
    duration_ms INTEGER NOT NULL,
    status TEXT NOT NULL,
    result TEXT,
    error TEXT,
    FOREIGN KEY (task_id) REFERENCES scheduled_tasks(id)
  );

  CREATE TABLE IF NOT EXISTS kv_store (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
  );
"""

public class DatabaseService {
    // TODO: Confirm RdbStore type name in Cangjie OpenHarmony SDK.
    var rdbStore: ?RdbStore = None

    public init() {}

    // --- Lifecycle ---

    public func init_(context: UIAbilityContext): Unit {
        // TODO: Verify getRdbStore sync API in Cangjie.
        // ArkTS was: await relationalStore.getRdbStore(context, STORE_CONFIG)
        rdbStore = relationalStore.getRdbStore(context, STORE_CONFIG)

        // Split CREATE_SCHEMA by ';' and execute each non-empty statement.
        // ArkTS: CREATE_SCHEMA.split(';').filter(s => s.trim().length > 0)
        let parts = CREATE_SCHEMA.split(";")
        for (part in parts) {
            let trimmed = part.trim()
            if (trimmed.size > 0) {
                rdbStore!.executeSql(trimmed)
            }
        }
        Logger.info("Database initialized")
    }

    // --- Chats ---

    public func ensureChat(chatId: String, name: String): Unit {
        // TODO: Replace with proper Cangjie time API. ArkTS: new Date().toISOString()
        let now = DateTime.now().toISOString()
        rdbStore!.executeSql(
            "INSERT OR IGNORE INTO chats (id, name, last_message_time, last_message_preview) VALUES (?, ?, ?, ?)",
            [chatId, name, now, ""]
        )
    }

    public func updateChatPreview(chatId: String, preview: String): Unit {
        // TODO: Replace with proper Cangjie time API.
        let now = DateTime.now().toISOString()
        let trimmedPreview = if (preview.size > 100) {
            preview[0..100]
        } else {
            preview
        }
        rdbStore!.executeSql(
            "UPDATE chats SET last_message_time = ?, last_message_preview = ? WHERE id = ?",
            [now, trimmedPreview, chatId]
        )
    }

    public func getAllChats(): ArrayList<ChatConversation> {
        // TODO: Verify querySql return type in Cangjie RDB API.
        let resultSet = rdbStore!.querySql(
            "SELECT id, name, last_message_time, last_message_preview FROM chats ORDER BY last_message_time DESC"
        )
        let chats = ArrayList<ChatConversation>()
        while (resultSet.goToNextRow()) {
            let chat = ChatConversation(
                id: resultSet.getString(resultSet.getColumnIndex("id")),
                name: resultSet.getString(resultSet.getColumnIndex("name")),
                lastMessageTime: resultSet.getString(resultSet.getColumnIndex("last_message_time")),
                lastMessagePreview: resultSet.getString(resultSet.getColumnIndex("last_message_preview"))
            )
            chats.append(chat)
        }
        resultSet.close()
        return chats
    }

    // --- Messages ---

    public func storeMessage(msg: ChatMessage): Unit {
        // TODO: Replace JSON.stringify with Cangjie std.json serialization for toolCalls.
        // ArkTS: msg.toolCalls ? JSON.stringify(msg.toolCalls) : null
        let toolCallsJson: ?String = None
        // TODO: Serialize msg.toolCalls to JSON string when toolCalls is not None.
        // Example: toolCallsJson = Some(JsonSerializer.serialize(msg.toolCalls!))

        let isFromMeInt: Int64 = if (msg.isFromMe) { 1 } else { 0 }

        rdbStore!.executeSql(
            "INSERT OR REPLACE INTO messages (id, chat_id, sender, sender_name, content, timestamp, is_from_me, tool_calls) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            [msg.id, msg.chatId, msg.sender, msg.senderName, msg.content, msg.timestamp, isFromMeInt, toolCallsJson]
        )
        updateChatPreview(msg.chatId, msg.content)
    }

    public func getMessages(chatId: String, limit: Int64 = 50): ArrayList<ChatMessage> {
        let resultSet = rdbStore!.querySql(
            "SELECT * FROM (SELECT id, chat_id, sender, sender_name, content, timestamp, is_from_me, tool_calls FROM messages WHERE chat_id = ? ORDER BY timestamp DESC LIMIT ?) ORDER BY timestamp",
            [chatId, limit]
        )
        let messages = ArrayList<ChatMessage>()
        while (resultSet.goToNextRow()) {
            let toolCallsStr = resultSet.getString(resultSet.getColumnIndex("tool_calls"))

            // TODO: Replace JSON.parse with Cangjie std.json deserialization for toolCalls.
            // ArkTS: JSON.parse(toolCallsStr) as Object[]
            var toolCalls: ?ArrayList<ToolCallRecord> = None
            if (toolCallsStr.size > 0 && toolCallsStr != "null") {
                try {
                    // TODO: Deserialize toolCallsStr JSON into ArrayList<ToolCallRecord>.
                    // Example: toolCalls = Some(JsonSerializer.deserialize<ArrayList<ToolCallRecord>>(toolCallsStr))
                    let _ = 0  // placeholder
                } catch (e: Exception) {
                    // Silently ignore malformed JSON, matching ArkTS behavior
                }
            }

            let msg = ChatMessage(
                id: resultSet.getString(resultSet.getColumnIndex("id")),
                chatId: resultSet.getString(resultSet.getColumnIndex("chat_id")),
                sender: resultSet.getString(resultSet.getColumnIndex("sender")),
                senderName: resultSet.getString(resultSet.getColumnIndex("sender_name")),
                content: resultSet.getString(resultSet.getColumnIndex("content")),
                timestamp: resultSet.getString(resultSet.getColumnIndex("timestamp")),
                isFromMe: resultSet.getLong(resultSet.getColumnIndex("is_from_me")) == 1,
                toolCalls: toolCalls
            )
            messages.append(msg)
        }
        resultSet.close()
        return messages
    }

    // --- Scheduled Tasks ---

    public func createTask(task: ScheduledTask): Unit {
        rdbStore!.executeSql(
            "INSERT INTO scheduled_tasks (id, chat_id, prompt, schedule_type, schedule_value, next_run, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            [task.id, task.chatId, task.prompt, task.scheduleType, task.scheduleValue, task.nextRun, task.status, task.createdAt]
        )
    }

    public func getTaskById(id: String): ?ScheduledTask {
        let resultSet = rdbStore!.querySql(
            "SELECT * FROM scheduled_tasks WHERE id = ?", [id]
        )
        var task: ?ScheduledTask = None
        if (resultSet.goToNextRow()) {
            task = Some(readTask(resultSet))
        }
        resultSet.close()
        return task
    }

    public func getAllTasks(): ArrayList<ScheduledTask> {
        let resultSet = rdbStore!.querySql(
            "SELECT * FROM scheduled_tasks ORDER BY created_at DESC"
        )
        let tasks = ArrayList<ScheduledTask>()
        while (resultSet.goToNextRow()) {
            tasks.append(readTask(resultSet))
        }
        resultSet.close()
        return tasks
    }

    public func getDueTasks(): ArrayList<ScheduledTask> {
        // TODO: Replace with proper Cangjie time API.
        let now = DateTime.now().toISOString()
        let resultSet = rdbStore!.querySql(
            "SELECT * FROM scheduled_tasks WHERE status = 'active' AND next_run IS NOT NULL AND next_run <= ? ORDER BY next_run",
            [now]
        )
        let tasks = ArrayList<ScheduledTask>()
        while (resultSet.goToNextRow()) {
            tasks.append(readTask(resultSet))
        }
        resultSet.close()
        return tasks
    }

    public func updateTaskStatus(id: String, status: String): Unit {
        rdbStore!.executeSql(
            "UPDATE scheduled_tasks SET status = ? WHERE id = ?", [status, id]
        )
    }

    public func updateTaskAfterRun(id: String, nextRun: ?String, lastResult: String): Unit {
        // TODO: Replace with proper Cangjie time API.
        let now = DateTime.now().toISOString()
        let newStatus: String = match (nextRun) {
            case None => "completed"
            case _ => "active"
        }
        rdbStore!.executeSql(
            "UPDATE scheduled_tasks SET next_run = ?, last_run = ?, last_result = ?, status = ? WHERE id = ?",
            [nextRun, now, lastResult, newStatus, id]
        )
    }

    public func deleteTask(id: String): Unit {
        rdbStore!.executeSql("DELETE FROM task_run_logs WHERE task_id = ?", [id])
        rdbStore!.executeSql("DELETE FROM scheduled_tasks WHERE id = ?", [id])
    }

    // --- Task Run Logs ---

    public func logTaskRun(log: TaskRunLog): Unit {
        rdbStore!.executeSql(
            "INSERT INTO task_run_logs (task_id, run_at, duration_ms, status, result, error) VALUES (?, ?, ?, ?, ?, ?)",
            [log.taskId, log.runAt, log.durationMs, log.status, log.result, log.error]
        )
    }

    // --- KV Store ---

    public func getKV(key: String): ?String {
        let resultSet = rdbStore!.querySql(
            "SELECT value FROM kv_store WHERE key = ?", [key]
        )
        var value: ?String = None
        if (resultSet.goToNextRow()) {
            value = Some(resultSet.getString(0))
        }
        resultSet.close()
        return value
    }

    public func setKV(key: String, value: String): Unit {
        rdbStore!.executeSql(
            "INSERT OR REPLACE INTO kv_store (key, value) VALUES (?, ?)", [key, value]
        )
    }

    // --- Private helpers ---

    private func readTask(resultSet: ResultSet): ScheduledTask {
        let nextRun: ?String = if (resultSet.isColumnNull(resultSet.getColumnIndex("next_run"))) {
            None
        } else {
            Some(resultSet.getString(resultSet.getColumnIndex("next_run")))
        }
        let lastRun: ?String = if (resultSet.isColumnNull(resultSet.getColumnIndex("last_run"))) {
            None
        } else {
            Some(resultSet.getString(resultSet.getColumnIndex("last_run")))
        }
        let lastResult: ?String = if (resultSet.isColumnNull(resultSet.getColumnIndex("last_result"))) {
            None
        } else {
            Some(resultSet.getString(resultSet.getColumnIndex("last_result")))
        }

        return ScheduledTask(
            id: resultSet.getString(resultSet.getColumnIndex("id")),
            chatId: resultSet.getString(resultSet.getColumnIndex("chat_id")),
            prompt: resultSet.getString(resultSet.getColumnIndex("prompt")),
            scheduleType: resultSet.getString(resultSet.getColumnIndex("schedule_type")),
            scheduleValue: resultSet.getString(resultSet.getColumnIndex("schedule_value")),
            nextRun: nextRun,
            lastRun: lastRun,
            lastResult: lastResult,
            status: resultSet.getString(resultSet.getColumnIndex("status")),
            createdAt: resultSet.getString(resultSet.getColumnIndex("created_at"))
        )
    }
}

// Singleton instance, matching ArkTS: export const dbService = new DatabaseService()
let dbService = DatabaseService()
