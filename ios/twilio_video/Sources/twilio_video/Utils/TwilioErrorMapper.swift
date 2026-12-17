import Foundation

class TwilioErrorMapper {
    static func toMap(error: Error?) -> [String: Any?] {
        guard let error = error else {
            return [
                "code": -1,
                "message": "Unknown error",
                "platformCode": nil
            ]
        }
        let nsError = error as NSError
        return [
            "code": nsError.code,
            "message": nsError.localizedDescription,
            "platformCode": String(nsError.code)
        ]
    }

    static func toMap(code: Int, message: String) -> [String: Any?] {
        return [
            "code": code,
            "message": message,
            "platformCode": String(code)
        ]
    }
}
