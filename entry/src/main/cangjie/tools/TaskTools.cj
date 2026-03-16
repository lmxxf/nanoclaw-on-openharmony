// Scheduled task management tools
// Ported from TaskTools.ets (ArkTS) to Cangjie
// Original: NanoClaw ipc-mcp-stdio.ts -> TaskTools.ets -> TaskTools.cj

package openclaw.tools

import std.collection.*
import std.time.*

import openclaw.services.*
import openclaw.models.*
import openclaw.utils.Logger
import openclaw.utils.{generateId, computeNextRun, getNextCronTime}

var defaultChatId: String = "default"

public func setTaskChatId(chatId: String): Unit {
    defaultChatId = chatId
}

func scheduleTask(input: HashMap<String, Any>): String {
    let promptAny = input.get("prompt")
    let prompt: String = match (promptAny) {
        case Some(v) => v as String
        case None => return "Error: prompt is required"
    }
    if (prompt.isEmpty()) {
        return "Error: prompt is required"
    }

    let scheduleTypeAny = input.get("schedule_type")
    let scheduleType: String = match (scheduleTypeAny) {
        case Some(v) => v as String
        case None => return "Error: schedule_type is required (cron, interval, or once)"
    }
    if (scheduleType.isEmpty()) {
        return "Error: schedule_type is required (cron, interval, or once)"
    }

    let scheduleValueAny = input.get("schedule_value")
    let scheduleValue: String = match (scheduleValueAny) {
        case Some(v) => v as String
        case None => return "Error: schedule_value is required"
    }
    if (scheduleValue.isEmpty()) {
        return "Error: schedule_value is required"
    }

    if (scheduleType != "cron" && scheduleType != "interval" && scheduleType != "once") {
        return "Error: schedule_type must be cron, interval, or once"
    }

    // Validate cron expression
    if (scheduleType == "cron") {
        try {
            // TODO: Verify DateTime.now() API in Cangjie std.time.
            getNextCronTime(scheduleValue, DateTime.now())
        } catch (e: Exception) {
            return "Error: invalid cron expression \"${scheduleValue}\": ${e.toString()}"
        }
    }

    // Validate interval
    if (scheduleType == "interval") {
        // TODO: Verify Int64.parse() exact API name in Cangjie.
        try {
            let ms = Int64.parse(scheduleValue)
            if (ms <= 0) {
                return "Error: interval must be a positive number of milliseconds, got \"${scheduleValue}\""
            }
        } catch (e: Exception) {
            return "Error: interval must be a positive number of milliseconds, got \"${scheduleValue}\""
        }
    }

    let id = generateId()
    // TODO: Replace with proper Cangjie time API. ArkTS: new Date().toISOString()
    let now = DateTime.now().toString()
    let nextRun = computeNextRun(scheduleType, scheduleValue, None)

    let task = ScheduledTask(
        id: id,
        chatId: defaultChatId,
        prompt: prompt,
        scheduleType: scheduleType,
        scheduleValue: scheduleValue,
        nextRun: nextRun,
        lastRun: None,
        lastResult: None,
        status: "active",
        createdAt: now
    )

    dbService.createTask(task)
    Logger.info("Task created: ${id} (${scheduleType}: ${scheduleValue})")

    // Truncate prompt for display (substring 0..100)
    let promptPreview: String = if (prompt.size > 100) {
        prompt[0..100]
    } else {
        prompt
    }

    let nextRunStr: String = match (nextRun) {
        case Some(nr) => nr
        case None => "N/A"
    }

    return "Task scheduled (id: ${id})\n  Type: ${scheduleType}\n  Value: ${scheduleValue}\n  Next run: ${nextRunStr}\n  Prompt: ${promptPreview}"
}

func listTasks(_input: HashMap<String, Any>): String {
    let tasks = dbService.getAllTasks()

    if (tasks.size == 0) {
        return "No scheduled tasks"
    }

    // Build lines list manually (replaces .map().join())
    var lines = StringBuilder()
    for (i in 0..tasks.size) {
        let t = tasks[i]
        if (i > 0) {
            lines.append("\n\n")
        }

        let nextRunStr: String = match (t.nextRun) {
            case Some(nr) => nr
            case None => "N/A"
        }

        // Truncate prompt for display (substring 0..80)
        let promptPreview: String = if (t.prompt.size > 80) {
            t.prompt[0..80]
        } else {
            t.prompt
        }

        lines.append("- [${t.status}] ${t.id}\n  ${t.scheduleType}: ${t.scheduleValue}\n  Next: ${nextRunStr}\n  Prompt: ${promptPreview}")
    }

    return "Scheduled tasks (${tasks.size}):\n\n${lines.toString()}"
}

func pauseTask(input: HashMap<String, Any>): String {
    let taskIdAny = input.get("task_id")
    let taskId: String = match (taskIdAny) {
        case Some(v) => v as String
        case None => return "Error: task_id is required"
    }
    if (taskId.isEmpty()) {
        return "Error: task_id is required"
    }

    let task = dbService.getTaskById(taskId)
    match (task) {
        case None => return "Error: task ${taskId} not found"
        case Some(_) => ()
    }

    dbService.updateTaskStatus(taskId, "paused")
    return "Task ${taskId} paused"
}

func resumeTask(input: HashMap<String, Any>): String {
    let taskIdAny = input.get("task_id")
    let taskId: String = match (taskIdAny) {
        case Some(v) => v as String
        case None => return "Error: task_id is required"
    }
    if (taskId.isEmpty()) {
        return "Error: task_id is required"
    }

    let task = dbService.getTaskById(taskId)
    match (task) {
        case None => return "Error: task ${taskId} not found"
        case Some(_) => ()
    }

    dbService.updateTaskStatus(taskId, "active")
    return "Task ${taskId} resumed"
}

func cancelTask(input: HashMap<String, Any>): String {
    let taskIdAny = input.get("task_id")
    let taskId: String = match (taskIdAny) {
        case Some(v) => v as String
        case None => return "Error: task_id is required"
    }
    if (taskId.isEmpty()) {
        return "Error: task_id is required"
    }

    let task = dbService.getTaskById(taskId)
    match (task) {
        case None => return "Error: task ${taskId} not found"
        case Some(_) => ()
    }

    dbService.deleteTask(taskId)
    return "Task ${taskId} cancelled and deleted"
}

public func registerTaskTools(registry: ToolRegistry): Unit {
    // Build schedule_task schema as HashMap (replaces JSON.parse of schema string)
    // TODO: Construct proper JSON schema HashMap once JSON parsing is confirmed.
    let promptProp = HashMap<String, Any>()
    promptProp["type"] = "string"
    promptProp["description"] = "The prompt to execute when the task runs"

    let scheduleTypeEnum = ArrayList<String>()
    scheduleTypeEnum.append("cron")
    scheduleTypeEnum.append("interval")
    scheduleTypeEnum.append("once")

    let scheduleTypeProp = HashMap<String, Any>()
    scheduleTypeProp["type"] = "string"
    scheduleTypeProp["enum"] = scheduleTypeEnum
    scheduleTypeProp["description"] = "Type: cron (cron expression), interval (milliseconds), once (ISO datetime)"

    let scheduleValueProp = HashMap<String, Any>()
    scheduleValueProp["type"] = "string"
    scheduleValueProp["description"] = "For cron: 0 9 * * * (9 AM daily). For interval: 3600000 (1 hour in ms). For once: ISO datetime string."

    let scheduleProps = HashMap<String, Any>()
    scheduleProps["prompt"] = promptProp
    scheduleProps["schedule_type"] = scheduleTypeProp
    scheduleProps["schedule_value"] = scheduleValueProp

    let scheduleRequired = ArrayList<String>()
    scheduleRequired.append("prompt")
    scheduleRequired.append("schedule_type")
    scheduleRequired.append("schedule_value")

    let scheduleSchema = HashMap<String, Any>()
    scheduleSchema["type"] = "object"
    scheduleSchema["properties"] = scheduleProps
    scheduleSchema["required"] = scheduleRequired

    registry.registerTool(
        "schedule_task",
        "Schedule a recurring or one-time task. The task will run the given prompt at the specified schedule.",
        scheduleSchema,
        scheduleTask
    )

    // list_tasks schema (empty properties)
    let listSchema = HashMap<String, Any>()
    listSchema["type"] = "object"
    listSchema["properties"] = HashMap<String, Any>()

    registry.registerTool(
        "list_tasks",
        "List all scheduled tasks with their status, schedule, and next run time.",
        listSchema,
        listTasks
    )

    // pause_task schema
    let pauseTaskIdProp = HashMap<String, Any>()
    pauseTaskIdProp["type"] = "string"
    pauseTaskIdProp["description"] = "The task ID to pause"

    let pauseProps = HashMap<String, Any>()
    pauseProps["task_id"] = pauseTaskIdProp

    let pauseRequired = ArrayList<String>()
    pauseRequired.append("task_id")

    let pauseSchema = HashMap<String, Any>()
    pauseSchema["type"] = "object"
    pauseSchema["properties"] = pauseProps
    pauseSchema["required"] = pauseRequired

    registry.registerTool(
        "pause_task",
        "Pause a scheduled task. It will not run until resumed.",
        pauseSchema,
        pauseTask
    )

    // resume_task schema
    let resumeTaskIdProp = HashMap<String, Any>()
    resumeTaskIdProp["type"] = "string"
    resumeTaskIdProp["description"] = "The task ID to resume"

    let resumeProps = HashMap<String, Any>()
    resumeProps["task_id"] = resumeTaskIdProp

    let resumeRequired = ArrayList<String>()
    resumeRequired.append("task_id")

    let resumeSchema = HashMap<String, Any>()
    resumeSchema["type"] = "object"
    resumeSchema["properties"] = resumeProps
    resumeSchema["required"] = resumeRequired

    registry.registerTool(
        "resume_task",
        "Resume a paused task.",
        resumeSchema,
        resumeTask
    )

    // cancel_task schema
    let cancelTaskIdProp = HashMap<String, Any>()
    cancelTaskIdProp["type"] = "string"
    cancelTaskIdProp["description"] = "The task ID to cancel"

    let cancelProps = HashMap<String, Any>()
    cancelProps["task_id"] = cancelTaskIdProp

    let cancelRequired = ArrayList<String>()
    cancelRequired.append("task_id")

    let cancelSchema = HashMap<String, Any>()
    cancelSchema["type"] = "object"
    cancelSchema["properties"] = cancelProps
    cancelSchema["required"] = cancelRequired

    registry.registerTool(
        "cancel_task",
        "Cancel and delete a scheduled task permanently.",
        cancelSchema,
        cancelTask
    )

    Logger.info("Task tools registered")
}
