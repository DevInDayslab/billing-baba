import { beforeEach, describe, expect, test } from 'bun:test';
import type {
  BrandingPorts,
  TemplateChange,
} from '../../../src/modules/ai-assistant/actions/branding';
import { ConfirmationService } from '../../../src/modules/ai-assistant/actions/confirmation';
import type {
  SharePorts,
  ShareTarget,
} from '../../../src/modules/ai-assistant/actions/sharing';
import type {
  CommercePorts,
  PendingAction,
  PendingActionStore,
} from '../../../src/modules/ai-assistant/actions/types';
import { ToolRegistry } from '../../../src/modules/ai-assistant/tool-registry';
import {
  createTemplateTools,
  resolveAccent,
} from '../../../src/modules/ai-assistant/tools/template-tools';
import { AttachmentHold } from '../../../src/modules/media/attachment-hold';

const PHONE = '+919811111111';
const ctx = {
  accountId: 'a',
  businessId: 'b',
  role: 'owner' as const,
  phoneE164: PHONE,
};

class MemStore implements PendingActionStore {
  actions: PendingAction[] = [];
  async create(i: Omit<PendingAction, 'id' | 'status' | 'result'>) {
    const a: PendingAction = {
      ...i,
      id: `a${this.actions.length + 1}`,
      status: 'pending',
    };
    this.actions.push(a);
    return a;
  }
  async findLatestPending() {
    return (
      [...this.actions].reverse().find((a) => a.status === 'pending') ?? null
    );
  }
  async claim(id: string) {
    const a = this.actions.find((x) => x.id === id);
    if (!a || a.status !== 'pending') return false;
    a.status = 'executing';
    return true;
  }
  async complete(id: string) {
    const a = this.actions.find((x) => x.id === id);
    if (a) a.status = 'done';
  }
  async fail(id: string) {
    const a = this.actions.find((x) => x.id === id);
    if (a) a.status = 'failed';
  }
  async cancel(id: string) {
    const a = this.actions.find((x) => x.id === id);
    if (a) a.status = 'cancelled';
  }
}

let store: MemStore;
let hold: AttachmentHold;
let applied: TemplateChange[];
let sentTo: ShareTarget[];
let shareOk: boolean;
let target: ShareTarget | null;
let reg: ToolRegistry;

const branding: BrandingPorts = {
  getTemplate: async () => ({
    template: 'standard',
    accentColor: null,
    orientation: 'portrait',
    invoiceTextSize: 'medium',
    companyTextSize: 'large',
    companyName: 'Demo',
    address: '12 Main',
    phone: '9811111111',
    email: null,
    upiId: null,
    hasLogo: false,
    hasSignature: false,
    printLogo: true,
    printCompanyName: true,
    printAddress: true,
    printPhone: true,
    printGstin: true,
    showTerms: true,
    termsText: 'Thanks',
  }),
  applyTemplate: async (_c, change) => {
    applied.push(change);
  },
};

beforeEach(() => {
  store = new MemStore();
  hold = new AttachmentHold();
  applied = [];
  sentTo = [];
  shareOk = true;
  target = {
    kind: 'sales',
    id: 'd1',
    type: 'estimate',
    number: 'EST5',
    status: 'finalized',
    partyName: 'VEER SINGH',
    partyMobile: '9810000011',
    total: '25000',
  };
  const share: SharePorts = {
    find: async () => target,
    send: async (_c, t) => {
      sentTo.push(t);
      return shareOk
        ? { ok: true }
        : { ok: false, reason: 'outside the 24 hour window' };
    },
  };
  reg = new ToolRegistry(
    createTemplateTools({ branding, share, hold, store }),
    {
      isLicensed: async () => true,
    },
  );
});

const confirm = () =>
  new ConfirmationService(
    store,
    {} as unknown as CommercePorts,
    undefined,
    undefined,
    branding,
    {
      find: async () => target,
      send: async (_c, t) => {
        sentTo.push(t);
        return shareOk
          ? { ok: true }
          : { ok: false, reason: 'outside the 24 hour window' };
      },
    },
  );

describe('invoice template', () => {
  test('a change is previewed first and applied only after Confirm', async () => {
    const r = await reg.execute(
      'propose_update_invoice_template',
      {
        print_gstin: false,
        terms_text: 'No returns after 7 days.',
        upi_id: 'shop@okbank',
      },
      ctx,
    );
    expect(r.ok).toBe(true);
    expect(store.actions[0]?.previewText).toContain('No returns after 7 days.');
    expect(applied).toEqual([]);
    const done = await confirm().handle(PHONE, '1');
    expect(done?.kind).toBe('done');
    expect(applied[0]).toMatchObject({
      printGstin: false,
      termsText: 'No returns after 7 days.',
      upiId: 'shop@okbank',
    });
  });

  test('a logo needs a photo that was just sent', async () => {
    const none = await reg.execute(
      'propose_update_invoice_template',
      { logo_from_attached_image: true },
      ctx,
    );
    expect(none.ok).toBe(false);
    hold.set(PHONE, [
      {
        bytes: new Uint8Array(1000),
        mimeType: 'image/jpeg',
        analysis: null,
        fallbackTitle: 'logo',
        originalName: null,
      },
    ]);
    const ok = await reg.execute(
      'propose_update_invoice_template',
      { logo_from_attached_image: true },
      ctx,
    );
    expect(ok.ok).toBe(true);
    await confirm().handle(PHONE, '1');
    expect(applied[0]?.logo?.mimeType).toBe('image/jpeg');
  });

  test('big images, wrong files, bad phone/UPI and an empty request are refused', async () => {
    hold.set(PHONE, [
      {
        bytes: new Uint8Array(3 * 1024 * 1024),
        mimeType: 'image/png',
        analysis: null,
        fallbackTitle: 'x',
        originalName: null,
      },
    ]);
    expect(
      (
        await reg.execute(
          'propose_update_invoice_template',
          { logo_from_attached_image: true },
          ctx,
        )
      ).ok,
    ).toBe(false);
    hold.set(PHONE, [
      {
        bytes: new Uint8Array(100),
        mimeType: 'application/pdf',
        analysis: null,
        fallbackTitle: 'x',
        originalName: null,
      },
    ]);
    expect(
      (
        await reg.execute(
          'propose_update_invoice_template',
          { logo_from_attached_image: true },
          ctx,
        )
      ).ok,
    ).toBe(false);
    expect(
      (
        await reg.execute(
          'propose_update_invoice_template',
          { phone: '123' },
          ctx,
        )
      ).ok,
    ).toBe(false);
    expect(
      (
        await reg.execute(
          'propose_update_invoice_template',
          { upi_id: 'nope' },
          ctx,
        )
      ).ok,
    ).toBe(false);
    expect(
      (await reg.execute('propose_update_invoice_template', {}, ctx)).ok,
    ).toBe(false);
    expect(store.actions).toHaveLength(0);
  });
});

describe('signature', () => {
  test('a signature photo is previewed, then stored as the signature; it needs a photo', async () => {
    const none = await reg.execute(
      'propose_update_invoice_template',
      { signature_from_attached_image: true },
      ctx,
    );
    expect(none.ok).toBe(false);
    hold.set(PHONE, [
      {
        bytes: new Uint8Array(1000),
        mimeType: 'image/png',
        analysis: null,
        fallbackTitle: 'sig',
        originalName: null,
      },
    ]);
    const ok = await reg.execute(
      'propose_update_invoice_template',
      { signature_from_attached_image: true },
      ctx,
    );
    expect(ok.ok).toBe(true);
    expect(store.actions[0]?.previewText).toContain('Signature image');
    await confirm().handle(PHONE, '1');
    expect(applied[0]?.signature?.mimeType).toBe('image/png');
  });
});

describe('templates', () => {
  test('picking a template and a colour is one preview and maps to the settings', async () => {
    const r = await reg.execute(
      'propose_update_invoice_template',
      {
        business_name: 'Devindays',
        template: 'modern',
        accent_color: 'navy',
        invoice_text_size: 'large',
      },
      ctx,
    );
    expect(r.ok).toBe(true);
    expect(store.actions[0]?.previewText).toContain('Business name: Devindays');
    expect(store.actions[0]?.previewText).toContain('Template: Modern');
    expect(store.actions[0]?.previewText).toContain('Accent colour: navy');
    await confirm().handle(PHONE, '1');
    expect(applied[0]).toMatchObject({
      businessName: 'Devindays',
      template: 'modern',
      accentColor: '#1e3a8a',
      invoiceTextSize: 'large',
    });
    expect(resolveAccent('#0A66C2')).toBe('#0a66c2');
    expect(resolveAccent('default')).toBeNull();
  });

  test('only the three templates exist; thermal paper and unknown colours are refused', async () => {
    expect(
      (
        await reg.execute(
          'propose_update_invoice_template',
          { template: 'fancy' },
          ctx,
        )
      ).ok,
    ).toBe(false);
    expect(
      (
        await reg.execute(
          'propose_update_invoice_template',
          { paper: 'thermal_3inch' },
          ctx,
        )
      ).ok,
    ).toBe(false);
    expect(
      (
        await reg.execute(
          'propose_update_invoice_template',
          { accent_color: 'bluish-purple-ish' },
          ctx,
        )
      ).ok,
    ).toBe(false);
    expect(store.actions).toHaveLength(0);
  });
});

describe('send to the party', () => {
  test('previews who gets what, sends only after Confirm', async () => {
    const r = await reg.execute(
      'send_document_to_party',
      { document_number: 'EST5' },
      ctx,
    );
    expect(r.ok).toBe(true);
    expect(store.actions[0]?.previewText).toContain('VEER SINGH');
    expect(store.actions[0]?.previewText).toContain('+91 98100 00011');
    expect(store.actions[0]?.previewText).toContain(
      'Quotation EST5 - Veer Singh.pdf',
    );
    expect(sentTo).toEqual([]);
    const done = await confirm().handle(PHONE, '1');
    expect(done?.kind).toBe('done');
    expect(sentTo[0]?.number).toBe('EST5');
  });

  test('cancel sends nothing', async () => {
    await reg.execute(
      'send_document_to_party',
      { document_number: 'EST5' },
      ctx,
    );
    await confirm().handle(PHONE, '3');
    expect(sentTo).toEqual([]);
  });

  test('a party without a mobile, a cancelled document and an unknown number are refused', async () => {
    target = { ...(target as ShareTarget), partyMobile: null };
    expect(
      (
        await reg.execute(
          'send_document_to_party',
          { document_number: 'EST5' },
          ctx,
        )
      ).ok,
    ).toBe(false);
    target = {
      ...(target as ShareTarget),
      partyMobile: '9810000011',
      status: 'cancelled',
    };
    expect(
      (
        await reg.execute(
          'send_document_to_party',
          { document_number: 'EST5' },
          ctx,
        )
      ).ok,
    ).toBe(false);
    target = null;
    expect(
      (
        await reg.execute(
          'send_document_to_party',
          { document_number: 'X' },
          ctx,
        )
      ).ok,
    ).toBe(false);
    expect(store.actions).toHaveLength(0);
  });

  test('if WhatsApp refuses, the owner is told and offered the PDF', async () => {
    shareOk = false;
    await reg.execute(
      'send_document_to_party',
      { document_number: 'EST5' },
      ctx,
    );
    const r = await confirm().handle(PHONE, '1');
    expect(r?.kind).toBe('failed');
    expect(r?.reply).toContain('send PDF EST5');
  });
});
