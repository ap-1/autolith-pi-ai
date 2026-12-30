import { getBundledModels } from "@oh-my-pi/pi-catalog/models";

export interface Model {
  name: string;
  contextWindow: number | null;
  efforts: readonly string[];
}

export function listModels(): Model[] {
  return getBundledModels("anthropic").map((model) => ({
    name: model.id,
    contextWindow: model.contextWindow,
    efforts: model.thinking?.efforts ?? [],
  }));
}
