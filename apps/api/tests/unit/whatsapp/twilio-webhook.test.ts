import { describe, expect, test } from 'bun:test';
import {
  buildWebhookUrl,
  isValidTwilioSignature,
  parseInboundMessage,
  parseStatusCallback,
  parseWhatsAppAddress,
  signTwilioRequest,
} from '../../../src/modules/whatsapp/twilio-webhook';

const TOKEN = 'test_auth_token_123';
const URL = 'https://api.example.com/api/v1/webhooks/whatsapp/twilio';
const PARAMS = {
  MessageSid: 'SM1',
  From: 'whatsapp:+919811111111',
  Body: 'Hi',
};

describe('twilio signature', () => {
  test('accepts a correctly signed request', () => {
    const signature = signTwilioRequest(TOKEN, URL, PARAMS);
    expect(
      isValidTwilioSignature({
        authToken: TOKEN,
        signature,
        url: URL,
        params: PARAMS,
      }),
    ).toBe(true);
  });

  test('rejects a wrong token, tampered params, other url and missing header', () => {
    const signature = signTwilioRequest(TOKEN, URL, PARAMS);
    expect(
      isValidTwilioSignature({
        authToken: 'other',
        signature,
        url: URL,
        params: PARAMS,
      }),
    ).toBe(false);
    expect(
      isValidTwilioSignature({
        authToken: TOKEN,
        signature,
        url: URL,
        params: { ...PARAMS, Body: 'Hacked' },
      }),
    ).toBe(false);
    expect(
      isValidTwilioSignature({
        authToken: TOKEN,
        signature,
        url: `${URL}/x`,
        params: PARAMS,
      }),
    ).toBe(false);
    expect(
      isValidTwilioSignature({
        authToken: TOKEN,
        signature: undefined,
        url: URL,
        params: PARAMS,
      }),
    ).toBe(false);
  });

  test('buildWebhookUrl joins without double slashes', () => {
    expect(buildWebhookUrl('https://a.com/', '/api/v1/x?y=1')).toBe(
      'https://a.com/api/v1/x?y=1',
    );
  });
});

describe('parsing', () => {
  test('parseWhatsAppAddress', () => {
    expect(parseWhatsAppAddress('whatsapp:+919811111111')).toBe(
      '+919811111111',
    );
    expect(parseWhatsAppAddress('+14155238886')).toBe('+14155238886');
    expect(parseWhatsAppAddress('whatsapp:9811111111')).toBeNull();
    expect(parseWhatsAppAddress(undefined)).toBeNull();
  });

  test('parseInboundMessage text', () => {
    const m = parseInboundMessage(PARAMS);
    expect(m).toMatchObject({
      messageSid: 'SM1',
      phoneE164: '+919811111111',
      body: 'Hi',
      numMedia: 0,
      media: [],
    });
  });

  test('parseInboundMessage media + button', () => {
    const m = parseInboundMessage({
      ...PARAMS,
      Body: '',
      NumMedia: '2',
      MediaUrl0: 'https://m/1',
      MediaContentType0: 'image/jpeg',
      MediaUrl1: 'https://m/2',
      MediaContentType1: 'application/pdf',
      ButtonPayload: 'confirm:abc',
    });
    expect(m?.body).toBeNull();
    expect(m?.media).toEqual([
      { url: 'https://m/1', content_type: 'image/jpeg' },
      { url: 'https://m/2', content_type: 'application/pdf' },
    ]);
    expect(m?.buttonPayload).toBe('confirm:abc');
  });

  test('parseInboundMessage rejects unusable payloads', () => {
    expect(parseInboundMessage({ From: 'whatsapp:+919811111111' })).toBeNull();
    expect(
      parseInboundMessage({ MessageSid: 'SM1', From: 'garbage' }),
    ).toBeNull();
  });

  test('parseStatusCallback', () => {
    expect(
      parseStatusCallback({ MessageSid: 'SM1', MessageStatus: 'delivered' }),
    ).toEqual({
      messageSid: 'SM1',
      status: 'delivered',
      errorCode: null,
    });
    expect(
      parseStatusCallback({
        MessageSid: 'SM1',
        MessageStatus: 'failed',
        ErrorCode: '63016',
      })?.errorCode,
    ).toBe('63016');
    expect(parseStatusCallback({})).toBeNull();
  });
});
