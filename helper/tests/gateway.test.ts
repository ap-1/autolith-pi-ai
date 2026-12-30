import { expect, test } from "bun:test";
import { AuthStorage, type FetchImpl } from "@oh-my-pi/pi-ai";
import { startGateway } from "../src/gateway.ts";

const MODEL = "claude-opus-5-5";

function streamReply(block: object, delta: object, stopReason: string): Response {
  const events = [
    {
      type: "message_start",
      message: {
        id: "msg_1",
        type: "message",
        role: "assistant",
        model: MODEL,
        content: [],
        stop_reason: null,
        usage: { input_tokens: 10, output_tokens: 0 },
      },
    },
    { type: "content_block_start", index: 0, content_block: block },
    { type: "content_block_delta", index: 0, delta },
    { type: "content_block_stop", index: 0 },
    {
      type: "message_delta",
      delta: { stop_reason: stopReason },
      usage: { output_tokens: 5 },
    },
    { type: "message_stop" },
  ];

  const body = events
    .map((event) => `event: ${event.type}\ndata: ${JSON.stringify(event)}\n\n`)
    .join("");

  return new Response(body, {
    headers: { "Content-Type": "text/event-stream" },
  });
}

function toolCallReply(name: string, input: object): Response {
  return streamReply(
    { type: "tool_use", id: "toolu_1", name, input: {} },
    { type: "input_json_delta", partial_json: JSON.stringify(input) },
    "tool_use",
  );
}

function textReply(text: string): Response {
  return streamReply({ type: "text", text: "" }, { type: "text_delta", text }, "end_turn");
}

async function signedInStorage(): Promise<AuthStorage> {
  const storage = await AuthStorage.create(":memory:");

  await storage.credentials.set("anthropic", {
    type: "oauth",
    access: "sk-ant-oat01-fake",
    refresh: "fake",
    expires: Date.now() + 24 * 60 * 60 * 1000,
  });

  return storage;
}

test("forwards tool calls and tool results", async () => {
  let forwarded = "";

  const anthropic: FetchImpl = async (url, init) => {
    const request = new Request(url as string, init as RequestInit);

    if (!request.url.includes("/v1/messages")) {
      return new Response("{}", { status: 404 });
    }

    const body = Bun.gunzipSync(await request.arrayBuffer());
    forwarded = new TextDecoder().decode(body);

    if (forwarded.includes('"tool_result"')) {
      return textReply("Done.");
    }

    const [tool] = JSON.parse(forwarded).tools;
    return toolCallReply(tool.name, { path: "notes.txt" });
  };

  const storage = await signedInStorage();
  const gateway = startGateway(storage, anthropic);

  async function send(messages: object[]): Promise<string> {
    const response = await fetch(`${gateway.url}/v1/messages`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${gateway.token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: MODEL,
        max_tokens: 1024,
        stream: true,
        system: "Follow the house rules.",
        tools: [
          {
            name: "read_file",
            description: "Read a file",
            input_schema: { type: "object" },
          },
        ],
        messages,
      }),
    });

    return response.text();
  }

  try {
    const question = { role: "user", content: "What is in notes.txt?" };

    const toolCall = await send([question]);
    expect(toolCall).toContain('"name":"read_file"');
    expect(toolCall).toContain("notes.txt");

    const answer = await send([
      question,
      {
        role: "assistant",
        content: [
          {
            type: "tool_use",
            id: "toolu_1",
            name: "read_file",
            input: { path: "notes.txt" },
          },
        ],
      },
      {
        role: "user",
        content: [{ type: "tool_result", tool_use_id: "toolu_1", content: "buy milk" }],
      },
    ]);
    expect(answer).toContain("Done.");

    expect(forwarded).toContain("Follow the house rules.");
    expect(forwarded).toContain("buy milk");
  } finally {
    await gateway.close();
    storage.close();
  }
});
