import AppKit
import Foundation

final class ClaudeService {
    let apiKey: String
    private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    init(apiKey: String) {
        self.apiKey = apiKey
    }

    func analyze(imageData: Data) async throws -> String {
        let base64 = imageData.base64EncodedString()

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let body: [String: Any] = [
            "model": "claude-opus-4-7",
            "max_tokens": 1024,
            "messages": [[
                "role": "user",
                "content": [
                    [
                        "type": "image",
                        "source": [
                            "type": "base64",
                            "media_type": "image/jpeg",
                            "data": base64
                        ]
                    ],
                    [
                        "type": "text",
                        "text": """
                        Look at this screenshot carefully. Identify the main question, quiz, problem, or task visible on screen.

                        Response rules:
                        - Multiple choice / quiz with variants (A/B/C/D, 1/2/3/4, etc.): reply with ONLY the correct variant label and the answer text. Example: "B) Photosynthesis". No explanation unless the question explicitly asks for one.
                        - Coding problem: include working code.
                        - Other questions: give a clear, direct answer.

                        Be concise. Do not restate the question or list wrong options.
                        """
                    ]
                ]
            ]]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            let body = String(data: data, encoding: .utf8) ?? "unknown error"
            throw ClaudeError.apiError(http.statusCode, body)
        }

        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let content = json["content"] as? [[String: Any]],
            let first = content.first,
            let text = first["text"] as? String
        else {
            throw ClaudeError.invalidResponse
        }

        return text
    }

    enum ClaudeError: LocalizedError {
        case invalidResponse
        case apiError(Int, String)

        var errorDescription: String? {
            switch self {
            case .invalidResponse: return "Unexpected API response"
            case .apiError(let code, let msg): return "API \(code): \(msg)"
            }
        }
    }
}
