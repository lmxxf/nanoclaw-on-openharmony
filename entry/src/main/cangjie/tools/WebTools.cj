// Web tools - fetch URLs and search
// Ported from WebTools.ets (ArkTS) to Cangjie

package openclaw.tools

import std.collection.*
import std.regex.*

import openclaw.services.*
import openclaw.utils.Logger
import openclaw.utils.{stripHtmlTags, truncateText}

// TODO: Verify ohos.net.http import path and API surface in Cangjie for OpenHarmony.
// ArkTS: import { http } from '@kit.NetworkKit'
import ohos.net.http.*

func webFetch(input: HashMap<String, Any>): String {
    let urlAny = input.get("url")
    let url: String = match (urlAny) {
        case Some(v) => v as String
        case None => return "Error: url is required"
    }
    if (url.isEmpty()) {
        return "Error: url is required"
    }

    try {
        // TODO: Verify http.createHttp() API in Cangjie OpenHarmony SDK.
        let httpRequest = http.createHttp()
        let header = HashMap<String, String>()
        header["User-Agent"] = "OHClaw/1.0 (HarmonyOS)"
        header["Accept"] = "text/html,application/xhtml+xml,text/plain"

        // TODO: Verify HttpRequestOptions construction in Cangjie.
        let response = httpRequest.request(url, HttpRequestOptions(
            method: RequestMethod.GET,
            header: header,
            connectTimeout: 15000,
            readTimeout: 30000
        ))
        httpRequest.destroy()

        if (response.responseCode != 200) {
            return "Error: HTTP ${response.responseCode}"
        }

        let body = response.result as String
        let text = stripHtmlTags(body)
        return truncateText(text, 50000)
    } catch (e: Exception) {
        return "Error fetching URL: ${e.toString()}"
    }
}

func webSearch(input: HashMap<String, Any>): String {
    let queryAny = input.get("query")
    let query: String = match (queryAny) {
        case Some(v) => v as String
        case None => return "Error: query is required"
    }
    if (query.isEmpty()) {
        return "Error: query is required"
    }

    // Use DuckDuckGo HTML search (no API key needed)
    try {
        // TODO: Replace encodeURIComponent with Cangjie URL-encoding utility.
        // Cangjie may have std.net.URLEncoder or similar; using placeholder.
        let encodedQuery = encodeURIComponent(query)
        let url = "https://html.duckduckgo.com/html/?q=${encodedQuery}"

        // TODO: Verify http.createHttp() API in Cangjie OpenHarmony SDK.
        let httpRequest = http.createHttp()
        let header = HashMap<String, String>()
        header["User-Agent"] = "OHClaw/1.0 (HarmonyOS)"
        header["Accept"] = "text/html"

        let response = httpRequest.request(url, HttpRequestOptions(
            method: RequestMethod.GET,
            header: header,
            connectTimeout: 15000,
            readTimeout: 30000
        ))
        httpRequest.destroy()

        if (response.responseCode != 200) {
            return "Search error: HTTP ${response.responseCode}"
        }

        let body = response.result as String
        // Extract search results from DuckDuckGo HTML
        let results = extractDDGResults(body)

        if (results.size == 0) {
            return "No results found for: ${query}"
        }

        // Join results with double newline
        // TODO: Consider ArrayList.joinToString() if available in Cangjie std.
        var joined = StringBuilder()
        for (i in 0..results.size) {
            if (i > 0) {
                joined.append("\n\n")
            }
            joined.append(results[i])
        }

        return "Search results for \"${query}\":\n\n${joined.toString()}"
    } catch (e: Exception) {
        return "Search error: ${e.toString()}"
    }
}

func extractDDGResults(html: String): ArrayList<String> {
    let results = ArrayList<String>()
    // Extract result snippets from DuckDuckGo HTML
    // Pattern: <a class="result__a" href="...">title</a> ... <a class="result__snippet">snippet</a>
    let resultBlocks = html.split("result__body")

    var i: Int64 = 1
    while (i < resultBlocks.size && results.size < 8) {
        let block = resultBlocks[i]

        // Extract title: result__a...href="URL"...>TITLE<
        // TODO: Verify Regex match/find API in Cangjie std.regex.
        let titlePattern = Regex("result__a[^>]*href=\"([^\"]*)\"[^>]*>([^<]*)<")
        let titleMatch = titlePattern.find(block)

        // Extract snippet: result__snippet...>SNIPPET
        let snippetPattern = Regex("result__snippet[^>]*>([^<]*)")
        let snippetMatch = snippetPattern.find(block)

        match (titleMatch) {
            case Some(m) =>
                // TODO: Verify Regex group access API. Assuming m.group(1), m.group(2).
                let url = m.group(1).trim()
                let title = m.group(2).trim()
                let snippet: String = match (snippetMatch) {
                    case Some(sm) => sm.group(1).trim()
                    case None => ""
                }
                let num = results.size + 1
                results.append("${num}. ${title}\n   ${url}\n   ${snippet}")
            case None => ()
        }

        i += 1
    }

    return results
}

// TODO: Implement proper URL encoding for Cangjie.
// This is a placeholder; replace with std.net.URLEncoder or equivalent.
func encodeURIComponent(s: String): String {
    // Placeholder: minimal percent-encoding for common special characters.
    var result = s
    result = result.replace(" ", "%20")
    result = result.replace("&", "%26")
    result = result.replace("=", "%3D")
    result = result.replace("+", "%2B")
    result = result.replace("#", "%23")
    result = result.replace("?", "%3F")
    return result
}

public func registerWebTools(registry: ToolRegistry): Unit {
    // Build fetch schema as HashMap (replaces JSON.parse of schema string)
    // TODO: Construct proper JSON schema HashMap once JSON parsing is confirmed.
    let fetchUrlProp = HashMap<String, Any>()
    fetchUrlProp["type"] = "string"
    fetchUrlProp["description"] = "The URL to fetch"

    let fetchProps = HashMap<String, Any>()
    fetchProps["url"] = fetchUrlProp

    let fetchRequired = ArrayList<String>()
    fetchRequired.append("url")

    let fetchSchema = HashMap<String, Any>()
    fetchSchema["type"] = "object"
    fetchSchema["properties"] = fetchProps
    fetchSchema["required"] = fetchRequired

    registry.registerTool(
        "web_fetch",
        "Fetch the content of a web page. Returns the text content with HTML tags stripped.",
        fetchSchema,
        webFetch
    )

    // Build search schema as HashMap
    let searchQueryProp = HashMap<String, Any>()
    searchQueryProp["type"] = "string"
    searchQueryProp["description"] = "Search query"

    let searchProps = HashMap<String, Any>()
    searchProps["query"] = searchQueryProp

    let searchRequired = ArrayList<String>()
    searchRequired.append("query")

    let searchSchema = HashMap<String, Any>()
    searchSchema["type"] = "object"
    searchSchema["properties"] = searchProps
    searchSchema["required"] = searchRequired

    registry.registerTool(
        "web_search",
        "Search the web using DuckDuckGo. Returns search results with titles, URLs, and snippets.",
        searchSchema,
        webSearch
    )

    Logger.info("Web tools registered")
}
