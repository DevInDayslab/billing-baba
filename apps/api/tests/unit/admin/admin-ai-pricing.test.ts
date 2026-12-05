import { describe, expect, it } from 'bun:test';
import {
  estimateCostInr,
  getAiPricing,
} from '../../../src/modules/admin/admin.ai.service';

describe('AI cost estimate', () => {
  it('uses list prices for the configured model', () => {
    const p = getAiPricing({
      GEMINI_MODEL: 'gemini-flash-latest',
    } as NodeJS.ProcessEnv);
    expect(p.source).toBe('default');
    expect(p.inputUsdPerMTok).toBe(0.3);
    // 1M in + 1M out = $0.30 + $2.50 = $2.80 -> x85
    expect(estimateCostInr(p, 1_000_000, 1_000_000)).toBe(238);
  });

  it('prices the lite model cheaper and honours overrides', () => {
    const lite = getAiPricing({
      GEMINI_MODEL: 'gemini-flash-lite-latest',
    } as NodeJS.ProcessEnv);
    expect(lite.outputUsdPerMTok).toBeLessThan(1);
    const env = getAiPricing({
      GEMINI_MODEL: 'custom',
      AI_COST_INPUT_USD_PER_MTOK: '1',
      AI_COST_OUTPUT_USD_PER_MTOK: '2',
      AI_USD_INR: '100',
    } as NodeJS.ProcessEnv);
    expect(env.source).toBe('env');
    expect(estimateCostInr(env, 1_000_000, 1_000_000)).toBe(300);
  });

  it('flags an unknown model and falls back to flash pricing', () => {
    const p = getAiPricing({ GEMINI_MODEL: 'mystery' } as NodeJS.ProcessEnv);
    expect(p.source).toBe('unknown-model');
    expect(p.inputUsdPerMTok).toBe(0.3);
  });

  it('is zero for no usage', () => {
    expect(estimateCostInr(getAiPricing({} as NodeJS.ProcessEnv), 0, 0)).toBe(
      0,
    );
  });
});
