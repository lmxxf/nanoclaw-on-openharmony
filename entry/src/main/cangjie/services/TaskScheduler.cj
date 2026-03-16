// Simplified task scheduler - ported from TaskScheduler.ets (ArkTS) to Cangjie
// Polls DB every 60s for due tasks, runs them through AgentCore

package openclaw.services

import std.time.*

import openclaw.models.*
import openclaw.utils.Logger
import openclaw.utils.computeNextRun

let SCHEDULER_POLL_INTERVAL: Int64 = 60000 // 60 seconds

public class TaskScheduler {
    var running: Bool = false

    public init() {}

    public func start(): Unit {
        if (this.running) { return }
        this.running = true
        Logger.info("TaskScheduler started")
        this.poll()
    }

    public func stop(): Unit {
        this.running = false
        Logger.info("TaskScheduler stopped")
    }

    private func poll(): Unit {
        if (!this.running) { return }

        try {
            let dueTasks = dbService.getDueTasks()
            if (dueTasks.size > 0) {
                Logger.info("Found ${dueTasks.size} due tasks")
            }

            for (task in dueTasks) {
                this.runTask(task)
            }
        } catch (e: Exception) {
            Logger.error("Scheduler poll error: ${e.message}")
        }

        // Schedule next poll via spawn + sleep (replaces setTimeout)
        if (this.running) {
            spawn {
                sleep(Duration.millisecond * SCHEDULER_POLL_INTERVAL)
                if (this.running) {
                    this.poll()
                }
            }
        }
    }

    private func runTask(task: ScheduledTask): Unit {
        // TODO: Replace with proper Cangjie time API for epoch millis.
        let startTime = DateTime.now()
        Logger.info("Running task: ${task.id}")

        var result: ?String = None
        var error: ?String = None

        try {
            // Run the task prompt through the agent
            agentCore.runAgent(task.prompt, task.chatId) { event =>
                match (event) {
                    case Text(content) => result = Some(content)
                    case Error(msg) => error = Some(msg)
                    case _ => ()
                }
            }
        } catch (e: Exception) {
            error = Some(e.message)
            Logger.error("Task ${task.id} failed: ${e.message}")
        }

        // TODO: Replace with proper Cangjie time API for duration calculation.
        let endTime = DateTime.now()
        let durationMs = (endTime.toUnixTimeStamp().toMilliseconds()
            - startTime.toUnixTimeStamp().toMilliseconds())

        // Determine status string
        let statusStr: String = match (error) {
            case Some(_) => "error"
            case None => "success"
        }

        // Log the run
        // TODO: Replace DateTime.now().toString() with proper ISO 8601 formatting.
        dbService.logTaskRun(TaskRunLog(
            taskId: task.id,
            runAt: DateTime.now().toString(),
            durationMs: durationMs,
            status: statusStr,
            result: result,
            error: error
        ))

        // Compute next run
        let nextRun = computeNextRun(task.scheduleType, task.scheduleValue, task.nextRun)
        let resultStr: String = result ?? ""
        let resultSummary: String = match (error) {
            case Some(e) => "Error: ${e}"
            case None =>
                if (resultStr.size > 0) {
                    resultStr[0..min(200, resultStr.size)]
                } else {
                    "Completed"
                }
        }
        dbService.updateTaskAfterRun(task.id, nextRun, resultSummary)

        Logger.info("Task ${task.id} completed in ${durationMs}ms")
    }
}

// TODO: Verify min() is available or use a manual comparison.
func min(a: Int64, b: Int64): Int64 {
    if (a < b) { a } else { b }
}

// Singleton
let taskScheduler = TaskScheduler()
