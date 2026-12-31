// A streaming model whose whole answer is the `x-goog-api-client` header it was sent. Prints its
// port, and exits when its input closes.

const http = require("node:http");

const server = http.createServer((request, response) => {
    const content = request.headers["x-goog-api-client"] ?? "none";
    response.writeHead(200, { "Content-Type": "text/event-stream" });
    response.write(`data: ${JSON.stringify({ choices: [{ delta: { content }, finish_reason: "stop" }] })}\n\n`);
    response.end("data: [DONE]\n\n");
});
server.listen(0, "127.0.0.1", () => console.log(server.address().port));
process.stdin.resume().on("end", () => process.exit(0));
