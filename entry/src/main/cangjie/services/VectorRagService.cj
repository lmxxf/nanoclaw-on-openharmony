// VectorRagService — Vector RAG retrieval
// Ported from VectorRagService.ets (ArkTS) to Cangjie
// Uses SiliconFlow BGE-M3 for embeddings, SQLite for vector storage, cosine similarity for retrieval.
// Fallback: returns empty results when API unavailable, caller degrades to keyword match.

package openclaw.services

import std.collection.*
import std.math.*

// TODO: Verify the correct Cangjie import paths for OpenHarmony RDB, HTTP, and Ability APIs.
// ArkTS originals:
//   import { relationalStore } from '@kit.ArkData'
//   import { http } from '@kit.NetworkKit'
// Cangjie equivalents are provisional:
import ohos.data.relationalStore.*
import ohos.net.http.*
import ohos.ability.common.*

import openclaw.utils.Logger

// ============================================================
// Types (ArkTS interface -> Cangjie class)
// ============================================================

public class VectorRagConfig {
    var apiKey: String
    var apiUrl: String
    var model: String

    public init(apiKey: String, apiUrl: String, model: String) {
        this.apiKey = apiKey
        this.apiUrl = apiUrl
        this.model = model
    }
}

class EmbeddingRequest {
    var model: String
    var input: ArrayList<String>
    var encodingFormat: String

    public init(model: String, input: ArrayList<String>, encodingFormat: String) {
        this.model = model
        this.input = input
        this.encodingFormat = encodingFormat
    }
}

class EmbeddingDataItem {
    var embedding: ArrayList<Float64>
    var index: Int64
    var object_: String

    public init(embedding: ArrayList<Float64>, index: Int64, object_: String) {
        this.embedding = embedding
        this.index = index
        this.object_ = object_
    }
}

class EmbeddingResponse {
    var data: ArrayList<EmbeddingDataItem>
    var model: String
    var object_: String

    public init(data: ArrayList<EmbeddingDataItem>, model: String, object_: String) {
        this.data = data
        this.model = model
        this.object_ = object_
    }
}

public class ScoredVectorChunk {
    var text: String
    var score: Float64
    var docId: String

    public init(text: String, score: Float64, docId: String) {
        this.text = text
        this.score = score
        this.docId = docId
    }
}

public class KbChunkInput {
    var docId: String
    var text: String
    var keywords: ArrayList<String>

    public init(docId: String, text: String, keywords: ArrayList<String>) {
        this.docId = docId
        this.text = text
        this.keywords = keywords
    }
}

// ArkTS: type VectorRagStatus = 'uninitialized' | 'indexing' | 'ready' | 'fallback'
// Using String constants; enum is also possible but String matches existing codebase style.

// ============================================================
// Constants
// ============================================================

let VECTOR_DB_NAME: String = "vector_rag.db"
let TABLE_CHUNKS: String = "kb_vector_chunks"
let TABLE_META: String = "kb_meta"
let BATCH_SIZE: Int64 = 5

let CREATE_CHUNKS_SQL: String =
    "CREATE TABLE IF NOT EXISTS ${TABLE_CHUNKS} (" +
    "id INTEGER PRIMARY KEY AUTOINCREMENT," +
    "doc_id TEXT NOT NULL," +
    "chunk_index INTEGER NOT NULL," +
    "chunk_text TEXT NOT NULL," +
    "embedding BLOB NOT NULL)"

let CREATE_META_SQL: String =
    "CREATE TABLE IF NOT EXISTS ${TABLE_META} (" +
    "key TEXT PRIMARY KEY," +
    "value TEXT NOT NULL)"

// ============================================================
// VectorRagService
// ============================================================

public class VectorRagService {
    // TODO: Confirm RdbStore type name in Cangjie OpenHarmony SDK.
    var store: ?RdbStore = None
    var config: ?VectorRagConfig = None
    var status: String = "uninitialized"

    public init() {}

    // --------------------------------------------------------
    // Public API
    // --------------------------------------------------------

    public func getStatus(): String {
        return this.status
    }

    public func isReady(): Bool {
        return this.status == "ready"
    }

    // ArkTS was async; Cangjie uses synchronous calls.
    public func init_(context: UIAbilityContext, config: VectorRagConfig): Unit {
        this.config = config

        if (config.apiKey.size == 0) {
            Logger.info("[VectorRAG] No API key, fallback to keyword RAG")
            this.status = "fallback"
            return
        }

        try {
            // TODO: Verify StoreConfig construction in Cangjie RDB API.
            let storeConfig = StoreConfig(name: VECTOR_DB_NAME, securityLevel: SecurityLevel.S1)
            this.store = relationalStore.getRdbStore(context, storeConfig)
            this.store!.executeSql(CREATE_CHUNKS_SQL)
            this.store!.executeSql(CREATE_META_SQL)
            Logger.info("[VectorRAG] Database initialized")
        } catch (e: Exception) {
            Logger.error("[VectorRAG] DB init failed: ${e}")
            this.status = "fallback"
        }
    }

    public func buildIndex(chunks: ArrayList<KbChunkInput>): Bool {
        if (this.store == None || this.config == None || this.status == "fallback") {
            return false
        }

        // Check if index is up to date
        let existingCount = getMetaValue("chunk_count")
        if (existingCount == chunks.size.toString()) {
            Logger.info("[VectorRAG] Index up to date (${existingCount} chunks), skip")
            this.status = "ready"
            return true
        }

        this.status = "indexing"
        Logger.info("[VectorRAG] Building index for ${chunks.size} chunks...")

        try {
            // Clear old data
            this.store!.executeSql("DELETE FROM ${TABLE_CHUNKS}")

            // Batch compute embeddings
            var i: Int64 = 0
            while (i < chunks.size) {
                // Manual slice: chunks[i ..< min(i + BATCH_SIZE, chunks.size)]
                let batchEnd = if (i + BATCH_SIZE < chunks.size) { i + BATCH_SIZE } else { chunks.size }
                let batch = ArrayList<KbChunkInput>()
                var bi = i
                while (bi < batchEnd) {
                    batch.append(chunks[bi])
                    bi = bi + 1
                }

                let texts = ArrayList<String>()
                for (c in batch) {
                    texts.append(c.text)
                }

                let embeddings = callEmbeddingApi(texts)

                if (embeddings == None || embeddings!.size != texts.size) {
                    let got: Int64 = if (embeddings != None) { embeddings!.size } else { 0 }
                    // TODO: Verify Cangjie Exception constructor.
                    throw Exception("Embedding API returned wrong count: expected ${texts.size}, got ${got}")
                }

                var j: Int64 = 0
                while (j < batch.size) {
                    let chunk = batch[j]
                    let embedding = embeddings![j]
                    let blob = floatArrayToBlob(embedding)

                    // TODO: Verify ValuesBucket / HashMap<String, Any> usage for Cangjie RDB insert.
                    // ArkTS: relationalStore.ValuesBucket = { 'doc_id': ..., 'chunk_index': ..., ... }
                    let row = HashMap<String, Any>()
                    row["doc_id"] = chunk.docId
                    row["chunk_index"] = i + j
                    row["chunk_text"] = chunk.text
                    row["embedding"] = blob
                    this.store!.insert(TABLE_CHUNKS, row)
                    j = j + 1
                }

                // TODO: Verify Int64 integer division and ceiling in Cangjie math.
                let batchNum = i / BATCH_SIZE + 1
                let totalBatches = (chunks.size + BATCH_SIZE - 1) / BATCH_SIZE
                Logger.info("[VectorRAG] Indexed batch ${batchNum}/${totalBatches}")

                i = i + BATCH_SIZE
            }

            setMetaValue("chunk_count", chunks.size.toString())

            this.status = "ready"
            Logger.info("[VectorRAG] Index built successfully: ${chunks.size} chunks")
            return true
        } catch (e: Exception) {
            Logger.error("[VectorRAG] buildIndex failed: ${e}")
            this.status = "fallback"
            return false
        }
    }

    public func retrieveByVector(query: String, topK: Int64): ArrayList<String> {
        if (this.store == None || this.config == None || this.status != "ready") {
            return ArrayList<String>()
        }

        try {
            // 1. Compute query embedding
            let queryTexts = ArrayList<String>()
            queryTexts.append(query)
            let queryEmbeddings = callEmbeddingApi(queryTexts)
            if (queryEmbeddings == None || queryEmbeddings!.size == 0) {
                return ArrayList<String>()
            }
            let queryVec = queryEmbeddings![0]

            // 2. Full table scan with cosine similarity
            // TODO: Verify RdbPredicates constructor and query API in Cangjie.
            let predicates = RdbPredicates(TABLE_CHUNKS)
            let columns = ArrayList<String>()
            columns.append("chunk_text")
            columns.append("doc_id")
            columns.append("embedding")
            let resultSet = this.store!.query(predicates, columns)

            let scored = ArrayList<ScoredVectorChunk>()
            while (resultSet.goToNextRow()) {
                let text = resultSet.getString(resultSet.getColumnIndex("chunk_text"))
                let docId = resultSet.getString(resultSet.getColumnIndex("doc_id"))
                let blob = resultSet.getBlob(resultSet.getColumnIndex("embedding"))
                let chunkVec = blobToFloatArray(blob)
                let score = cosineSimilarity(queryVec, chunkVec)
                scored.append(ScoredVectorChunk(text: text, score: score, docId: docId))
            }
            resultSet.close()

            // 3. Sort by score descending
            // TODO: Verify ArrayList sort API in Cangjie. May need sortBy or custom comparator.
            scored.sortBy { a: ScoredVectorChunk, b: ScoredVectorChunk =>
                if (b.score > a.score) { 1 }
                else if (b.score < a.score) { -1 }
                else { 0 }
            }

            // Take top-K
            let results = ArrayList<String>()
            let limit = if (topK < scored.size) { topK } else { scored.size }
            var ri: Int64 = 0
            while (ri < limit) {
                results.append(scored[ri].text)
                ri = ri + 1
            }

            let topScore: String = if (scored.size > 0) {
                // TODO: Verify Float64 formatting to 4 decimal places in Cangjie.
                scored[0].score.toString()
            } else {
                "N/A"
            }
            let queryPreview = if (query.size > 30) { query[0..30] } else { query }
            Logger.info("[VectorRAG] Retrieved ${results.size} chunks for query: ${queryPreview} (top score: ${topScore})")

            return results
        } catch (e: Exception) {
            Logger.error("[VectorRAG] retrieveByVector failed: ${e}")
            return ArrayList<String>()
        }
    }

    // --------------------------------------------------------
    // Embedding API
    // --------------------------------------------------------

    private func callEmbeddingApi(texts: ArrayList<String>): ?ArrayList<ArrayList<Float64>> {
        if (this.config == None) {
            return None
        }
        let cfg = this.config!

        // TODO: Verify Cangjie JSON serialization for HTTP request body.
        // ArkTS: JSON.stringify({ model, input, encoding_format })
        // Cangjie: Use std.json or manual string construction.
        let inputJson = ArrayList<String>()
        for (t in texts) {
            // TODO: Properly escape JSON strings (quotes, backslashes, etc.)
            inputJson.append("\"${t}\"")
        }
        // TODO: Replace with proper JSON serializer. Manual construction is fragile.
        let bodyStr = "{\"model\":\"${cfg.model}\",\"input\":[${String.join(inputJson, ",")}],\"encoding_format\":\"float\"}"

        Logger.info("[VectorRAG] Embedding API call: ${texts.size} texts")

        // TODO: Verify Cangjie HTTP API (ohos.net.http) usage.
        // ArkTS: http.createHttp() -> request(url, options)
        let httpRequest = http.createHttp()
        try {
            let headers = HashMap<String, String>()
            headers["Content-Type"] = "application/json"
            headers["Authorization"] = "Bearer ${cfg.apiKey}"

            // TODO: Verify HttpRequestOptions construction in Cangjie.
            let response = httpRequest.request(cfg.apiUrl, HttpRequestOptions(
                method: RequestMethod.POST,
                header: headers,
                extraData: bodyStr,
                readTimeout: 30000,
                connectTimeout: 10000,
                expectDataType: HttpDataType.STRING
            ))

            httpRequest.destroy()

            let responseStr: String = match (response.result) {
                case Some(r) => r as String
                case None => ""
            }

            // TODO: Replace with proper Cangjie JSON deserialization.
            // ArkTS: JSON.parse(responseStr) as EmbeddingResponse
            // Cangjie: Use std.json to parse into EmbeddingResponse fields.
            let parsed = parseEmbeddingResponse(responseStr)

            if (parsed == None || parsed!.data.size == 0) {
                Logger.error("[VectorRAG] Embedding API returned empty data")
                return None
            }

            // Sort by index to ensure correct order
            let sortedData = parsed!.data
            // TODO: Verify ArrayList sort in Cangjie.
            sortedData.sortBy { a: EmbeddingDataItem, b: EmbeddingDataItem =>
                if (a.index < b.index) { -1 }
                else if (a.index > b.index) { 1 }
                else { 0 }
            }

            let result = ArrayList<ArrayList<Float64>>()
            for (item in sortedData) {
                result.append(item.embedding)
            }

            let dim: Int64 = if (result.size > 0) { result[0].size } else { 0 }
            Logger.info("[VectorRAG] Embedding API success: ${result.size} vectors, dim=${dim}")

            return result
        } catch (e: Exception) {
            httpRequest.destroy()
            Logger.error("[VectorRAG] Embedding API failed: ${e}")
            return None
        }
    }

    // TODO: Implement proper JSON parsing for EmbeddingResponse.
    // This is a placeholder that needs std.json integration.
    private func parseEmbeddingResponse(json: String): ?EmbeddingResponse {
        // TODO: Use std.json to parse the JSON string into an EmbeddingResponse.
        // Example skeleton:
        //   let jsonObj = JsonParser.parse(json)
        //   let dataArray = jsonObj["data"] as JsonArray
        //   for (item in dataArray) {
        //       let embeddingArr = item["embedding"] as JsonArray
        //       let floats = ArrayList<Float64>()
        //       for (v in embeddingArr) { floats.append(v as Float64) }
        //       ...
        //   }
        //   return Some(EmbeddingResponse(...))
        return None  // placeholder
    }

    // --------------------------------------------------------
    // Vector math
    // --------------------------------------------------------

    private func cosineSimilarity(a: ArrayList<Float64>, b: ArrayList<Float64>): Float64 {
        var dot: Float64 = 0.0
        var normA: Float64 = 0.0
        var normB: Float64 = 0.0
        // TODO: Verify min() for Int64 in Cangjie. May be std.math.min or similar.
        let len: Int64 = if (a.size < b.size) { a.size } else { b.size }
        var i: Int64 = 0
        while (i < len) {
            dot = dot + a[i] * b[i]
            normA = normA + a[i] * a[i]
            normB = normB + b[i] * b[i]
            i = i + 1
        }
        if (normA == 0.0 || normB == 0.0) {
            return 0.0
        }
        // TODO: Verify sqrt() for Float64 in Cangjie. May be std.math.sqrt or Float64.sqrt.
        return dot / (sqrt(normA) * sqrt(normB))
    }

    // TODO: Implement float <-> byte array conversion for embedding BLOB storage.
    // ArkTS used Float32Array and Uint8Array with shared ArrayBuffer.
    // Cangjie needs manual conversion: each Float32 = 4 bytes (IEEE 754).
    // Possible approach: Array<UInt8> or ByteArray with manual bit manipulation.

    private func floatArrayToBlob(arr: ArrayList<Float64>): Array<UInt8> {
        // TODO: Implement Float64 -> Float32 -> 4 bytes (little-endian) conversion.
        // Each float64 value should be narrowed to float32, then written as 4 bytes.
        // Pseudocode:
        //   let blob = Array<UInt8>(arr.size * 4, item: 0)
        //   for (i in 0..arr.size) {
        //       let f32bits = floatToIEEE754(arr[i].toFloat32())
        //       blob[i*4]   = (f32bits       ) & 0xFF
        //       blob[i*4+1] = (f32bits >> 8   ) & 0xFF
        //       blob[i*4+2] = (f32bits >> 16  ) & 0xFF
        //       blob[i*4+3] = (f32bits >> 24  ) & 0xFF
        //   }
        //   return blob
        let blob = Array<UInt8>(arr.size * 4, item: 0)
        return blob  // placeholder
    }

    private func blobToFloatArray(blob: Array<UInt8>): ArrayList<Float64> {
        // TODO: Implement 4 bytes (little-endian) -> Float32 -> Float64 conversion.
        // Reverse of floatArrayToBlob.
        // Pseudocode:
        //   let count = blob.size / 4
        //   let result = ArrayList<Float64>()
        //   for (i in 0..count) {
        //       let f32bits = blob[i*4] | (blob[i*4+1] << 8) | (blob[i*4+2] << 16) | (blob[i*4+3] << 24)
        //       result.append(ieee754ToFloat(f32bits).toFloat64())
        //   }
        //   return result
        let result = ArrayList<Float64>()
        return result  // placeholder
    }

    // --------------------------------------------------------
    // Metadata
    // --------------------------------------------------------

    private func getMetaValue(key: String): String {
        if (this.store == None) {
            return ""
        }
        try {
            // TODO: Verify RdbPredicates.equalTo API in Cangjie.
            let predicates = RdbPredicates(TABLE_META)
            predicates.equalTo("key", key)
            let columns = ArrayList<String>()
            columns.append("value")
            let resultSet = this.store!.query(predicates, columns)
            var value: String = ""
            if (resultSet.goToNextRow()) {
                value = resultSet.getString(resultSet.getColumnIndex("value"))
            }
            resultSet.close()
            return value
        } catch (e: Exception) {
            return ""
        }
    }

    private func setMetaValue(key: String, value: String): Unit {
        if (this.store == None) {
            return
        }
        try {
            // TODO: Verify RdbPredicates delete API in Cangjie.
            let delPredicates = RdbPredicates(TABLE_META)
            delPredicates.equalTo("key", key)
            this.store!.delete(delPredicates)

            // TODO: Verify ValuesBucket / HashMap<String, Any> usage for Cangjie RDB insert.
            let row = HashMap<String, Any>()
            row["key"] = key
            row["value"] = value
            this.store!.insert(TABLE_META, row)
        } catch (e: Exception) {
            Logger.error("[VectorRAG] setMetaValue failed: ${e}")
        }
    }
}

// Singleton instance, matching ArkTS: export const vectorRagService = new VectorRagService()
let vectorRagService = VectorRagService()
