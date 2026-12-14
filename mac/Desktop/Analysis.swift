import SwiftUI

struct AnalysisPreview: Identifiable {
    let id = UUID()
    let summary: String
}

// Only a count summary reaches this adapter. No access to Model, entries or credentials on disk.
enum WeeklyAnalysis {
    static func request(summary:String, key:String) throws -> URLRequest {
        let guide = """
        你正在帮助用户回顾使用 AI 的工作方式。只依据提供的汇总，以中文写一句有数字依据的观察，再提一个用户能对照原话回答的问题，共不超过100字。\
        句式由本机规则粗分，部分记录未分类。上周无数据时不比较。样本少或本周未结束时说明限制。\
        不臆测动机、工作内容或认知状态，不给依赖程度评分，不用标题、列表、符号标记或建议清单。
        """
        return try QwenClient.request(guide:guide,input:summary,key:key,structured:false)
    }
    static func read(_ data:Data,status:Int) throws -> String {
        try QwenClient.read(data,status:status,limit:300)
    }
    static func send(_ request:URLRequest) async throws -> String {
        try await QwenClient.send(request,limit:300)
    }
}

enum QwenClient {
    static func request(guide:String, input:String, key:String, structured:Bool) throws -> URLRequest {
        let token = key.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !token.isEmpty, token.utf8.allSatisfy({ $0 > 32 && $0 < 127 }) else { throw Failure.unavailable }
        var request = URLRequest(url:URL(string:"https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("Bearer " + token,forHTTPHeaderField:"Authorization")
        request.setValue("application/json",forHTTPHeaderField:"Content-Type")
        var body: Object = ["model":"qwen-plus","enable_thinking":false,"max_tokens":structured ? 900 : 256,
            "messages":[["role":"system","content":guide],["role":"user","content":input]]]
        if structured { body["response_format"] = ["type":"json_object"] }
        request.httpBody = try JSONSerialization.data(withJSONObject:body)
        return request
    }

    static func read(_ data:Data, status:Int, limit:Int) throws -> String {
        struct Response: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable { let content:String }
                let message: Message
                let finish_reason: String
            }
            let choices:[Choice]
        }
        guard status == 200, data.count < 65536,
              let first = try JSONDecoder().decode(Response.self,from:data).choices.first,
              first.finish_reason == "stop" else { throw Failure.unavailable }
        let text = first.message.content.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= limit else { throw Failure.unavailable }
        return text
    }

    static func send(_ request:URLRequest,limit:Int) async throws -> String {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        let session = URLSession(configuration:config, delegate:RejectRedirects(), delegateQueue:nil)
        defer { session.invalidateAndCancel() }
        let (data,response) = try await session.data(for:request)
        return try read(data,status:(response as? HTTPURLResponse)?.statusCode ?? 0,limit:limit)
    }
}

private final class RejectRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session:URLSession, task:URLSessionTask,
                    willPerformHTTPRedirection response:HTTPURLResponse, newRequest request:URLRequest,
                    completionHandler:@escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

struct AnalysisSheet: View {
    let preview: AnalysisPreview
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var result = ""
    @State private var error = ""
    @State private var running: Task<Void,Never>?

    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            Text("千问周回顾").font(.title2).bold()
            Text(preview.summary).lineSpacing(6).textSelection(.enabled)
            Divider()
            if !result.isEmpty {
                Text(verbatim:result).font(.title3).lineSpacing(5).textSelection(.enabled)
                Text("模型可能理解有误，请对照原话。关闭后不保留这次回答。").foregroundStyle(.secondary)
            } else if running != nil {
                ProgressView("正在等待千问回复…")
            } else {
                Text("将上面的统计和固定提示发给阿里云百炼（北京，qwen-plus）。不发送原话、理由或工具名。费用按你的百炼账户计，密钥仅本次使用。")
                SecureField("百炼 API Key",text:$key)
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            HStack {
                Spacer()
                Button(running == nil ? "关闭" : "取消请求") { running?.cancel(); dismiss() }.keyboardShortcut(.cancelAction)
                if result.isEmpty && running == nil {
                    Button("发送统计并分析") { submit() }
                        .buttonStyle(.borderedProminent)
                        .disabled(key.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
        }.padding(26).frame(width:540)
        .onDisappear { running?.cancel(); key = "" }
    }

    private func submit() {
        guard let request = try? WeeklyAnalysis.request(summary:preview.summary,key:key) else {
            error = "请检查密钥格式。"; return
        }
        key = ""
        error = ""
        running = Task { @MainActor in
            defer { running = nil }
            do { result = try await WeeklyAnalysis.send(request) }
            catch { self.error = "未获取有效回复。请检查网络、北京地域密钥及模型权限。本地回顾仍可使用。" }
        }
    }
}
