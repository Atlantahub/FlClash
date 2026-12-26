package com.follow.clash.service.models

data class NotificationParams(
    val title: String = DEFAULT_TITLE,
    val stopText: String = "STOP",
    val onlyStatisticsProxy: Boolean = false,
    val showStopAction: Boolean = true,
) {
    companion object {
        const val DEFAULT_TITLE = "Kuroclash"
    }
}
