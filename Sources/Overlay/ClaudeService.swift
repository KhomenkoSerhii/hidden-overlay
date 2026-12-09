import AppKit
import Foundation

/// An AI provider: which API dialect it speaks, which models it offers,
/// and which .env variable prefix holds its keys.
struct AIProvider {
    enum API {
        case openAICompatible(endpoint: URL)
        case anthropic
    }

    let name: String
    let keyPrefix: String
    let models: [String]
    let api: API
    /// Alternate model tried automatically on rate limit or missing-model errors.
    var fallbackModel: String? = nil

    static let all: [AIProvider] = [
        AIProvider(
            name: "Gemini",
            keyPrefix: "GEMINI_API_KEY",
            models: ["gemini-3.7-flash", "gemini-3.6-flash", "gemini-3.5-flash-lite"],
            api: .openAICompatible(endpoint: URL(string: "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions")!),
            fallbackModel: "gemini-3.5-flash-lite"
        ),
        AIProvider(
            name: "Groq",
            keyPrefix: "GROQ_API_KEY",
            models: ["qwen/qwen3.6-27b"],
            api: .openAICompatible(endpoint: URL(string: "https://api.groq.com/openai/v1/chat/completions")!)
        ),
        AIProvider(
            name: "Claude",
            keyPrefix: "ANTHROPIC_API_KEY",
            models: ["claude-opus-4-8", "claude-sonnet-5", "claude-haiku-4-5"],
            api: .anthropic,
            fallbackModel: "claude-haiku-4-5"
        ),
    ]

    static func named(_ name: String) -> AIProvider? {
        all.first { $0.name == name }
    }
}

/// Vision-based screenshot analysis across multiple AI providers.
final class ClaudeService {
    var provider: AIProvider
    var model: String
    var apiKey: String

    init(provider: AIProvider, model: String, apiKey: String) {
        self.provider = provider
        self.model = model
        self.apiKey = apiKey
    }

    private let prompt = """
    Look at this screenshot carefully. Identify the main question, quiz, problem, or task visible on screen.

    Response rules:
    - Multiple choice / quiz with variants (A/B/C/D, 1/2/3/4, etc.): reply with ONLY the correct variant label and the answer text. Example: "B) Photosynthesis". No explanation unless the question explicitly asks for one.
    - Coding problem: return only the working code unless an explanation is explicitly requested.
    - Other questions: answer in one short sentence, with a maximum of 35 words.

    Important:
    - You are answering from knowledge, not performing tasks. If the question asks what a command, code snippet, or action WOULD produce, reason it out and state the expected result. Never reply that you cannot run commands or interact with the environment.
    - Never say the answer cannot be determined. If uncertain, pick the most likely option and answer with it, optionally adding "(likely)".
    - Ignore which option is highlighted or pre-selected on screen; determine the correct answer yourself.

    Be extremely concise. Do not add an introduction, reasoning, caveats, a summary, restate the question, or list wrong options unless the user explicitly asks for those details.
    """

    func analyze(imageData: Data) async throws -> String {
        do {
            return try await analyze(imageData: imageData, model: model)
        } catch {
            guard let fallbackModel = provider.fallbackModel,
                  model != fallbackModel else { throw error }

            let answer = try await analyze(imageData: imageData, model: fallbackModel)
            // Keep using the model that recovered successfully instead of
            // repeating the same failed request on every capture.
            model = fallbackModel
            return answer
        }
    }

    private func analyze(imageData: Data, model: String) async throws -> String {
        switch provider.api {
        case .openAICompatible(let endpoint):
            return try await analyzeOpenAI(imageData: imageData, model: model, endpoint: endpoint)
        case .anthropic:
            return try await analyzeAnthropic(imageData: imageData, model: model)
        }
    }

    // MARK: - OpenAI-compatible (Gemini, Groq)

    private func analyzeOpenAI(imageData: Data, model: String, endpoint: URL) async throws -> String {
        let dataURI = "data:image/jpeg;base64,\(imageData.base64EncodedString())"

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 1024,
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "image_url", "image_url": ["url": dataURI]],
                    ["type": "text", "text": prompt],
                ]
            ]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await send(request)

        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = json["choices"] as? [[String: Any]],
            let message = choices.first?["message"] as? [String: Any],
            let text = message["content"] as? String
        else {
            throw ClaudeError.invalidResponse
        }
        return text
    }

    // MARK: - Anthropic Messages API (Claude)

    private func analyzeAnthropic(imageData: Data, model: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 1024,
            "messages": [[
                "role": "user",
                "content": [
                    [
                        "type": "image",
                        "source": [
                            "type": "base64",
                            "media_type": "image/jpeg",
                            "data": imageData.base64EncodedString(),
                        ]
                    ],
                    ["type": "text", "text": prompt],
                ]
            ]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await send(request)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ClaudeError.invalidResponse
        }
        if json["stop_reason"] as? String == "refusal" {
            return "The model declined to answer this request."
        }
        guard
            let content = json["content"] as? [[String: Any]],
            let text = content.first(where: { $0["type"] as? String == "text" })?["text"] as? String
        else {
            throw ClaudeError.invalidResponse
        }
        return text
    }

    // MARK: - Shared transport & error handling

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            if http.statusCode == 429 {
                throw ClaudeError.rateLimited(retrySeconds(from: data))
            }
            let body = String(data: data, encoding: .utf8) ?? "unknown error"
            throw ClaudeError.apiError(http.statusCode, shortAPIMessage(from: data) ?? body)
        }
        return data
    }

    /// Extracts a short human-readable message from an error body.
    /// Handles both OpenAI-style ({"error": {...}} possibly wrapped in an array)
    /// and Anthropic-style ({"type": "error", "error": {...}}) shapes.
    private func shortAPIMessage(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return nil }
        let dict = (root as? [[String: Any]])?.first ?? root as? [String: Any]
        guard let error = dict?["error"] as? [String: Any],
              let message = error["message"] as? String else { return nil }
        return message.components(separatedBy: "\n").first
    }

    private func retrySeconds(from data: Data) -> Int? {
        guard let body = String(data: data, encoding: .utf8),
              let range = body.range(of: #""retryDelay":\s*"(\d+)"#, options: .regularExpression),
              let seconds = Int(body[range].components(separatedBy: "\"").last ?? "") else { return nil }
        return seconds
    }

    enum ClaudeError: LocalizedError {
        case invalidResponse
        case apiError(Int, String)
        case rateLimited(Int?)

        var errorDescription: String? {
            switch self {
            case .invalidResponse:
                return "Unexpected API response"
            case .apiError(let code, let msg):
                return "API \(code): \(msg)"
            case .rateLimited(let seconds):
                let hint = seconds.map { "Try again in ~\($0)s." } ?? "Try again in a minute."
                return "Rate limit reached. \(hint)"
            }
        }
    }
}
