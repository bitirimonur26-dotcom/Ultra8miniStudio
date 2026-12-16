import Foundation

final class SafeAtomicStore<T: Codable> {
    private let fileURL: URL

    init(fileName: String) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.fileURL = docs.appendingPathComponent(fileName)
    }

    func load(defaultValue: T) -> T {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(T.self, from: data) else {
            return defaultValue
        }
        return decoded
    }

    func save(_ value: T) {
        DispatchQueue.global(qos: .utility).async { [fileURL] in
            if let data = try? JSONEncoder().encode(value) {
                try? data.write(to: fileURL, options: [.atomic])
            }
        }
    }
}
