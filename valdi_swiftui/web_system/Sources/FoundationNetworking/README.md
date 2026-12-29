# FoundationNetworking

Swift 6.4.1 的 swift-corelibs-foundation 里的 `FoundationNetworking`（Apache 2.0 带 Runtime Library Exception，见 `LICENSE.txt`），用在网页的 wasm 里。原来由 libcurl 传输的部分换成了 `PageTransport.swift`：由浏览器的 `fetch` 和 `WebSocket` 传输。

和原版的不同：

- 去掉了 libcurl、FTP 和只为它们存在的文件（`EasyHandle`、`MultiHandle`、`NativeProtocol`、`TransferState`、`BodySource`、`Message`），以及 `URLSessionTask.progress`（wasm 里没有 `Progress`）。
- wasm 的 Foundation 没有 `OperationQueue`，这里有一个按先后顺序执行的（`OperationQueue.swift`）；没有按名字的通知，所以凭据变化时不发通知。
- 浏览器不允许的，这里也做不到：服务器要允许网页来访问（CORS），重定向去了哪里问不到（要亲自决定重定向的请求会失败，而不是跟过去），WebSocket 不能自己发 ping，也不能带自定义的头。
