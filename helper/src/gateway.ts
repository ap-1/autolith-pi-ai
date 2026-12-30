import { randomBytes } from "node:crypto";
import type { AuthStorage, FetchImpl } from "@oh-my-pi/pi-ai";
import { startAuthGateway } from "@oh-my-pi/pi-ai/auth-gateway";
import { getBundledModel } from "@oh-my-pi/pi-catalog/models";

export interface Gateway {
  url: string;
  token: string;
  close(): Promise<void>;
}

export function startGateway(storage: AuthStorage, fetch?: FetchImpl): Gateway {
  const token = randomBytes(32).toString("hex");

  const server = startAuthGateway({
    bind: "127.0.0.1:0",
    bearerTokens: [token],
    resolveModel: (id) => getBundledModel("anthropic", id),
    storage,
    fetch,
  });

  return {
    url: server.url,
    token,
    close: () => server.close(),
  };
}
