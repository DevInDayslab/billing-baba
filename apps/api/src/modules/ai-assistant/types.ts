/** Provider-neutral conversation format (shaped like Gemini's, which is what we use first). */
export type LlmPart =
  | { text: string }
  /** Audio, image or PDF bytes (base64) for the model to read. Never stored in history. */
  | { inlineData: { mimeType: string; data: string } }
  | { functionCall: { name: string; args: Record<string, unknown> } }
  | {
      functionResponse: { name: string; response: Record<string, unknown> };
    };

export type LlmContent = { role: 'user' | 'model'; parts: LlmPart[] };

/** JSON-schema subset that Gemini accepts for tool parameters. */
export type ToolSchema = {
  type: 'OBJECT' | 'STRING' | 'NUMBER' | 'INTEGER' | 'BOOLEAN' | 'ARRAY';
  description?: string;
  properties?: Record<string, ToolSchema>;
  items?: ToolSchema;
  required?: string[];
  enum?: string[];
};

export type ToolDeclaration = {
  name: string;
  description: string;
  /** Omitted for tools without arguments (Gemini rejects an object with no properties). */
  parameters?: ToolSchema;
};

export type LlmUsage = { inputTokens: number; outputTokens: number };

export interface LlmClient {
  generate(input: {
    system: string;
    contents: LlmContent[];
    tools: ToolDeclaration[];
    /** Ask for a JSON answer only (cannot be combined with tools). */
    json?: boolean;
  }): Promise<{ content: LlmContent; usage: LlmUsage }>;
}
