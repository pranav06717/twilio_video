package com.vccl.twiliovideo.twilio_video.utils

import com.twilio.video.TwilioException

object TwilioErrorMapper {
    fun toMap(exception: TwilioException?): Map<String, Any?> {
        if (exception == null) {
            return mapOf(
                "code" to -1,
                "message" to "Unknown error",
                "platformCode" to null
            )
        }
        return mapOf(
            "code" to exception.code,
            "message" to (exception.message ?: "Twilio error"),
            "platformCode" to exception.code.toString()
        )
    }

    fun toMap(code: Int, message: String): Map<String, Any?> {
        return mapOf(
            "code" to code,
            "message" to message,
            "platformCode" to code.toString()
        )
    }
}
