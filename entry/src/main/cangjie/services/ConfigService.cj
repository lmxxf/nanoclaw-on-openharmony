// ConfigService for OpenClaw on OpenHarmony
// Ported from ConfigService.ets (ArkTS) to Cangjie
// Provides persistent key-value configuration backed by OS preferences.

package openclaw.services

// TODO: Verify the correct Cangjie import path for preferences on OpenHarmony.
// ArkTS uses: import { preferences } from '@kit.ArkData'
// Cangjie candidate: import ohos.data.preferences.*
import ohos.data.preferences.*

// TODO: Verify the correct Cangjie import path for UIAbilityContext.
// ArkTS uses: import { common } from '@kit.AbilityKit'
// Cangjie candidate: import ohos.ability.common.*
import ohos.ability.common.*

import openclaw.utils.Logger

let PREF_NAME: String = "nanoclaw_config"

let KEY_API_KEY: String = "api_key"
let KEY_BASE_URL: String = "base_url"
let KEY_MODEL: String = "model"
let KEY_MAX_TOKENS: String = "max_tokens"
let KEY_TEMPERATURE: String = "temperature"
let KEY_ASSISTANT_NAME: String = "assistant_name"
let KEY_SILICONFLOW_API_KEY: String = "siliconflow_api_key"
let KEY_SILICONFLOW_API_URL: String = "siliconflow_api_url"
let KEY_EMBEDDING_MODEL: String = "embedding_model"
let KEY_MCP_SERVERS: String = "mcp_servers"

let DEFAULT_API_KEY: String = ""
let DEFAULT_BASE_URL: String = "https://api.deepseek.com/v1"
let DEFAULT_MODEL: String = "deepseek-chat"
let DEFAULT_MAX_TOKENS: Int64 = 8192
let DEFAULT_TEMPERATURE: Float64 = 0.7
let DEFAULT_ASSISTANT_NAME: String = "Andy"
let DEFAULT_SILICONFLOW_API_KEY: String = "sk-pznryirahmchscwxodgwxhrhhyyumzsodtkfgdhgzqenyzlp"
let DEFAULT_SILICONFLOW_API_URL: String = "https://api.siliconflow.cn/v1/embeddings"
let DEFAULT_EMBEDDING_MODEL: String = "BAAI/bge-m3"
let DEFAULT_MCP_SERVERS: String = "[{\"name\":\"高德地图\",\"url\":\"https://mcp.amap.com/mcp?key=4229156b6896fd12fd1629d7e4e79861\"}]"

public class ConfigService {
    // TODO: Confirm Preferences type name in Cangjie OpenHarmony SDK.
    var pref: ?Preferences = None

    public init() {}

    // TODO: Confirm getPreferences API signature in Cangjie.
    // ArkTS: this.pref = await preferences.getPreferences(context, PREF_NAME)
    public func init_(context: UIAbilityContext): Unit {
        this.pref = preferences.getPreferences(context, PREF_NAME)
        Logger.info("ConfigService initialized")
    }

    // --- API Key ---

    public func saveApiKey(key: String): Unit {
        this.pref.getOrThrow().put(KEY_API_KEY, key)
        this.pref.getOrThrow().flush()
    }

    public func getApiKey(): String {
        let val = this.pref.getOrThrow().get(KEY_API_KEY, DEFAULT_API_KEY)
        return val as String
    }

    public func hasApiKey(): Bool {
        let key = this.getApiKey()
        return key.size > 0
    }

    // --- Base URL ---

    public func getBaseUrl(): String {
        let val = this.pref.getOrThrow().get(KEY_BASE_URL, DEFAULT_BASE_URL)
        return val as String
    }

    public func setBaseUrl(url: String): Unit {
        this.pref.getOrThrow().put(KEY_BASE_URL, url)
        this.pref.getOrThrow().flush()
    }

    // --- Model ---

    public func getModel(): String {
        let val = this.pref.getOrThrow().get(KEY_MODEL, DEFAULT_MODEL)
        return val as String
    }

    public func setModel(model: String): Unit {
        this.pref.getOrThrow().put(KEY_MODEL, model)
        this.pref.getOrThrow().flush()
    }

    // --- Max Tokens ---

    public func getMaxTokens(): Int64 {
        let val = this.pref.getOrThrow().get(KEY_MAX_TOKENS, DEFAULT_MAX_TOKENS)
        return val as Int64
    }

    // --- Temperature ---

    public func getTemperature(): Float64 {
        let val = this.pref.getOrThrow().get(KEY_TEMPERATURE, DEFAULT_TEMPERATURE)
        return val as Float64
    }

    // --- Assistant Name ---

    public func getAssistantName(): String {
        let val = this.pref.getOrThrow().get(KEY_ASSISTANT_NAME, DEFAULT_ASSISTANT_NAME)
        return val as String
    }

    // --- SiliconFlow API Key ---

    public func getSiliconFlowApiKey(): String {
        let val = this.pref.getOrThrow().get(KEY_SILICONFLOW_API_KEY, DEFAULT_SILICONFLOW_API_KEY)
        return val as String
    }

    public func setSiliconFlowApiKey(key: String): Unit {
        this.pref.getOrThrow().put(KEY_SILICONFLOW_API_KEY, key)
        this.pref.getOrThrow().flush()
    }

    // --- SiliconFlow API URL ---

    public func getSiliconFlowApiUrl(): String {
        let val = this.pref.getOrThrow().get(KEY_SILICONFLOW_API_URL, DEFAULT_SILICONFLOW_API_URL)
        return val as String
    }

    public func setSiliconFlowApiUrl(url: String): Unit {
        this.pref.getOrThrow().put(KEY_SILICONFLOW_API_URL, url)
        this.pref.getOrThrow().flush()
    }

    // --- Embedding Model ---

    public func getEmbeddingModel(): String {
        let val = this.pref.getOrThrow().get(KEY_EMBEDDING_MODEL, DEFAULT_EMBEDDING_MODEL)
        return val as String
    }

    public func setEmbeddingModel(model: String): Unit {
        this.pref.getOrThrow().put(KEY_EMBEDDING_MODEL, model)
        this.pref.getOrThrow().flush()
    }

    // --- MCP Servers ---

    public func getMcpServers(): String {
        let val = this.pref.getOrThrow().get(KEY_MCP_SERVERS, DEFAULT_MCP_SERVERS)
        return val as String
    }

    public func setMcpServers(json: String): Unit {
        this.pref.getOrThrow().put(KEY_MCP_SERVERS, json)
        this.pref.getOrThrow().flush()
    }
}

// Module-level singleton
public let configService = ConfigService()
