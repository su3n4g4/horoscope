package com.example.horoscope

import android.content.ContentValues
import android.os.Build
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * AI 出力を端末の「ダウンロード」へ保存するためのプラットフォーム実装。
 *
 * アプリのデータディレクトリへ書くとファイル管理アプリから見えないため、
 * MediaStore 経由で共有領域へ書く。**権限の要求は要らない**
 * （API 29 以降の Downloads コレクションは自分が追加したものだけ扱える）。
 *
 * 外へ送らない。書くのは端末内のダウンロードだけ。
 *
 * API 28 以下では null を返す。Dart 側がアプリ内保存へ切り替える。
 * （直接パスへ書く経路は scoped storage で塞がれていて、
 * targetSdk 36 では使えない）
 */
class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    METHOD_SAVE_TO_DOWNLOADS -> saveToDownloads(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun saveToDownloads(call: MethodCall, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            // 対応していないことを「失敗」にしない。呼び出し側が別の保存先へ回す。
            result.success(null)
            return
        }

        val fileName = call.argument<String>("fileName")
        val mimeType = call.argument<String>("mimeType")
        val contents = call.argument<String>("contents")
        if (fileName == null || mimeType == null || contents == null) {
            result.error("invalid_arguments", "fileName / mimeType / contents が必要です", null)
            return
        }

        try {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
                // 書き終わるまで他アプリへ見せない。
                put(MediaStore.Downloads.IS_PENDING, 1)
            }

            val resolver = contentResolver
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: run {
                    result.error("insert_failed", "ダウンロードへの登録に失敗しました", null)
                    return
                }

            resolver.openOutputStream(uri)?.use { stream ->
                stream.write(contents.toByteArray(Charsets.UTF_8))
            } ?: run {
                resolver.delete(uri, null, null)
                result.error("open_failed", "書き込み先を開けませんでした", null)
                return
            }

            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)

            // **同名があると MediaStore が名前を変える**（`(1)` が付く）。
            // 画面には実際に付いた名前を出すので、登録後に読み直す。
            val savedName = resolver.query(
                uri,
                arrayOf(MediaStore.Downloads.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            } ?: fileName

            result.success(
                mapOf(
                    "uri" to uri.toString(),
                    "fileName" to savedName,
                    "sizeInBytes" to contents.toByteArray(Charsets.UTF_8).size,
                )
            )
        } catch (error: Exception) {
            // 保存できなかったことは黙らせない。
            result.error("save_failed", error.message, null)
        }
    }

    private companion object {
        const val CHANNEL = "horoscope/downloads"
        const val METHOD_SAVE_TO_DOWNLOADS = "saveToDownloads"
    }
}
