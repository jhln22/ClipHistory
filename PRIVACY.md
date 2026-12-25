# Clipboard privacy / 剪贴板隐私

ClipHistory polls the general pasteboard while monitoring is enabled. History is stored in a local SQLite database at
`~/Library/Application Support/io.github.jhln22.ClipHistory/store.sqlite`.
Text, PNG images, thumbnails, file paths, timestamps and deduplication hashes can be stored. File entries reference paths. The app does not copy the files into its database.

There is no app-level database encryption, telemetry or cloud sync. Other processes with access to your user files and backups may be able to read the database. Opening a saved URL sends it to your browser. Pasting sends content to the destination application.

Use Settings to pause monitoring, disable types or exclude apps by bundle ID. Items marked concealed or transient are skipped. Filters depend on what the source app reports and cannot catch every secret. Avoid copying secrets while monitoring. Accessibility enables simulated paste. Without it you can copy and paste manually.

Delete individual entries with ⌘⌫. For a full local reset, quit the app and remove the database directory above, including any SQLite sidecar files. This does not clear system clipboard contents, backups or copies in other apps.

## 中文

开启监听后，应用会读取系统剪贴板，将文本、PNG 图片、缩略图、文件路径、时间和去重哈希存入上述本地数据库。文件记录只保存路径。数据库没有应用层加密，具有文件访问权限的程序或备份可能读取这些数据。应用没有遥测和云同步。打开链接会交给浏览器，粘贴会将内容发给目标应用。

可以暂停监听、按类型过滤或通过 Bundle ID 排除应用。应用跳过标记为隐藏或临时的记录，无法保证识别所有敏感内容。复制敏感信息前建议暂停监听。辅助功能权限用于模拟粘贴，未授权时可手动粘贴。

按 ⌘⌫ 删除单条记录。需要清空本分支全部本地历史时，先退出应用，再删除上述数据库所在的专用目录。这不会清除系统剪贴板、备份或其他应用中的副本。
