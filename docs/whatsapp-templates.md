# Billing Baba AI — WhatsApp interactive templates (Twilio Content)

Sender: `+91 95845 58455` ("BILLING BABA"), Twilio account "My First Twilio Account".

Templates are created in **Twilio Console → Messaging → Content Template Builder**.
They are used inside the 24-hour chat window (the owner always messages first),
so they are **saved, not submitted for WhatsApp approval**. Submit one only if a
template must be sent outside the window.

**Do not commit real Content SIDs** (repo rule, see `.env.example`). Store each
SID as a Railway environment variable and refer to it by its variable name.

## How button taps work

Each button has a fixed **ID**. When the owner taps it, Twilio posts the ID to
`/api/v1/webhooks/whatsapp/twilio` as `ButtonPayload` (already parsed by the
webhook). The ID never carries data: the server applies the tap to the owner's
**single latest pending action** (expires after 10 minutes), so an old or
forwarded button cannot approve anything else. Every button also has a typed
fallback ("reply 1 to confirm") for phones where buttons do not show.

Limits (WhatsApp): at most 3 quick-reply buttons per message, button title ≤ 25
characters in the builder (keep ≤ 20), one message body ≤ 1024 characters.

## Templates

### 1. `bb_confirm` — created and verified

- Env var: `TWILIO_CONTENT_SID_AI_CONFIRM`
- Type: Quick reply, language `en_GB`, status: saved (not submitted)
- Variable `{{1}}`: the preview text built by the server (party, lines, totals)
- Sample value: `Invoice for Sharma Traders: 10 kg Basmati Rice at ₹90, total ₹900`
- Body (real line breaks):
  ```
  Here is your preview:
  {{1}}

  Please confirm.
  ```
- Buttons: **Confirm** (`confirm`) · **Edit** (`edit`) · **Cancel** (`cancel`)
- Used for: invoice, quotation and new-party previews.

### 2. `bb_duplicate` — created and verified

- Env var: `TWILIO_CONTENT_SID_AI_DUPLICATE`
- Type: Quick reply, language `en_GB`
- Variable `{{1}}`: what it looks like, e.g. `INV-123 for Sharma Traders, ₹900, created 5 minutes ago`
- Body:
  ```
  This looks like a duplicate of:
  {{1}}

  Create it anyway?
  ```
- Buttons: **Create anyway** (`create_anyway`) · **Cancel** (`cancel`)

### 3. `bb_plans` — created and verified

- Env var: `TWILIO_CONTENT_SID_AI_PLANS`
- Type: **Call to action**, language `en_GB`
- Body (no variable): `Billing Baba AI is available on paid plans. Choose a plan to start.`
- Button: **Choose a plan** → URL `https://billingbaba.com/pricing`
- Used when an owner has no active paid licence.

## Full template list to create

Rules for every template: language **English (en_GB)**, press **Enter** for line
breaks, no quote marks, **fill every button ID**, fill the **sample value** for
each variable, click **Save** (not submit). Keep to one emoji per message and
only where it helps. Button titles stay at 20 characters or fewer. Variables
never sit at the very start or end of a body, so the template could be
submitted for approval later without edits.

### A. Onboarding (people who are not Billing Baba users yet)

**`bb_welcome`**: Quick reply
```
Namaste! 🙏 Welcome to Billing Baba.
Billing, stock and accounts, right here on WhatsApp.

How can I help you today?
```
Buttons: **Register my business** `register` · **I use Billing Baba** `existing` · **Learn more** `learn_more`

**`bb_business_type`**: List picker (button text `Choose type`)
```
What kind of business do you run?
```
Items (id → title): `retail` Retail shop · `wholesale` Wholesale · `distributor` Distributor · `manufacturer` Manufacturer · `services` Services · `restaurant` Restaurant or cafe · `other` Other

**`bb_has_gst`**: Quick reply
```
Does your business have a GSTIN? 🧾
```
Buttons: **Yes, I have GSTIN** `gst_yes` · **No GST** `gst_no`

**`bb_skip_step`**: Quick reply, variable `{{1}}` (sample: `Send your business address`)
```
Next step:
{{1}}

You can also skip this for now.
```
Buttons: **Skip** `skip` · **Cancel setup** `cancel_setup`

**`bb_pay_now`**: Call to action, variables `{{1}}` plan name (sample `Billing Baba Pro, 1 year`), `{{2}}` amount (sample `2,999`), `{{3}}` the end of the payment link (sample `AbC123`)
```
Your {{1}} plan is ready 🎉
Amount: ₹{{2}}

Tap below to pay securely with UPI, card or net banking.
```
Button: **Pay now** → `https://rzp.io/i/{{3}}`. **Create this one last**: I will generate a real
test link first to confirm Razorpay's short-link format, because the fixed part
of the URL cannot be changed after the template is saved. Until then the link
is sent as plain text, which works the same.

**`bb_payment_help`**: Quick reply (sent if the person writes while payment is pending)
```
Still waiting for your payment ⏳
What would you like to do?
```
Buttons: **I have paid** `paid` · **Send link again** `resend_link` · **Change plan** `change_plan`

**`bb_open_app`**: Call to action (no variables)
```
Payment received, you are all set! ✅
Your Billing Baba licence is active. Download the app to start billing, or just message me here.
```
Button: **Download the app** → `https://billingbaba.com/download`

Plan choice stays a numbered text list (plans and prices come from the
database), and the final "is this information correct?" step reuses `bb_confirm`.

### B. Owner assistant

**`bb_confirm`** (created): Confirm `confirm` · Edit `edit` · Cancel `cancel`

**`bb_duplicate`** (created): Create anyway `create_anyway` · Cancel `cancel`

**`bb_plans`** (created): Call to action, **Choose a plan** → `https://billingbaba.com/pricing`

**`bb_after_invoice`**: Quick reply, variables `{{1}}` invoice number (sample `INV-123`), `{{2}}` summary (sample `Sharma Traders, total ₹900`)
```
Invoice {{1}} created ✅
{{2}}

What next?
```
Buttons: **Send PDF** `send_pdf` · **New invoice** `new_invoice` · **Done** `done`

**`bb_after_quotation`**: Quick reply, variables `{{1}}` quotation number (sample `QT-45`), `{{2}}` summary (sample `Gupta Ji, total ₹1,000, valid 15 days`)
```
Quotation {{1}} created ✅
{{2}}

What next?
```
Buttons: **Convert to invoice** `convert_to_invoice` · **Send PDF** `send_pdf` · **Done** `done`

**`bb_after_party`**: Quick reply, variable `{{1}}` (sample `Rohit Sharma, 98XXXXXX10`)
```
Party added ✅
{{1}}

What next?
```
Buttons: **Create invoice** `invoice_for_party` · **Add another** `add_party` · **Done** `done`

**`bb_yes_no`**: Quick reply, variable `{{1}}` (sample `Should I use the catalogue price of ₹45?`)
```
Quick question 🤔
{{1}}
```
Buttons: **Yes** `yes` · **No** `no`

**`bb_try_again`**: Quick reply, variable `{{1}}` (sample `I could not reach the server`)
```
Something went wrong ⚠️
{{1}}

Would you like to try again?
```
Buttons: **Try again** `retry` · **Cancel** `cancel`

Business picker and ambiguous choices (two Sharmas, which item) use numbered
text, because the options change every time.

### C. Messages we start ourselves (need WhatsApp approval, create later)

These are the only ones that must be **submitted** (category Utility), because
they go out when the person has not written in the last 24 hours.

**`bb_onboarding_resume`**: Quick reply
```
Hi, you started setting up your Billing Baba business 👋
Want to pick up where you left off?
```
Buttons: **Continue** `continue_setup` · **Not now** `not_now`

**`bb_licence_expiring`**: Call to action, variable `{{1}}` days (sample `7`)
```
Your Billing Baba licence expires in {{1}} days ⏳
Renew now so billing and your assistant keep working.
```
Button: **Renew now** → `https://billingbaba.com/pricing`

**`bb_payment_failed`**: Call to action
```
Your Billing Baba payment did not go through ⚠️
No money was kept if it was deducted. You can try again.
```
Button: **Try again** → `https://billingbaba.com/pricing`

**`bb_referral_reward`**: Quick reply, variable `{{1}}` (sample `30`)
```
Good news! 🎁
Your referral worked and {{1}} extra licence days were added.
```
Button: **Great, thanks** `ok`

## Creating a template (checklist)

1. Content Template Builder → **Create new** → name, language, type.
2. Body: press **Enter** for line breaks (do not type `\n`), no quote marks, put words before and after `{{1}}`.
3. Add buttons; fill the **ID** of every button (empty IDs cannot be told apart).
4. **Add variable** → fill the **sample value** in the dialog.
5. Click **Save** (not "Save and submit for WhatsApp approval").
6. Copy the Content SID (`HX…`), store it in Railway as the env var above.

## Status

| Template | Created | Env var set on Railway | Used by code |
|---|---|---|---|
| `bb_confirm`, `bb_duplicate`, `bb_plans` | yes (verified through the Content API) | no | no |
| All other templates above | no | no | no |

Env var naming: `TWILIO_CONTENT_SID_AI_<NAME>` in upper case, for example
`TWILIO_CONTENT_SID_AI_WELCOME`. The code will read the SID by template name,
so setting these is optional: text replies always work without them.
