# Billing Baba AI: what is built and how to test it

Branch `feat/billing-baba-ai`, deployed to production. WhatsApp number: +91 95845 58455.
Voice notes and photos are not built yet (the assistant says it reads text only).

## Before you start

The number you text from must belong to a Billing Baba **owner with an active paid licence**
and at least one business. Otherwise you get the sign-up or plan flow instead of the assistant.
Compare every answer with the same screen in the Billing Baba app.

## 1. Sign-up and plans (unregistered number)

| Send | Expect |
|---|---|
| Hi | Welcome with 3 buttons (Register my business / I use Billing Baba / Learn more) |
| Tap Register my business, answer the questions | Summary, then plan list with prices from the database |
| Pick the 1-month plan | Razorpay payment link; after paying, "Payment received" and the business is created |
| CANCEL (any step) | Setup cancelled |

## 2. Business questions (read only)

| Send | Expect |
|---|---|
| Aaj ka business kaisa raha? | Summary: sales, purchases, payments received, customer outstanding, low-stock items, then offers the profit summary |
| Haan, profit bhi batao | Profit for the same period |
| Is mahine ke top 5 customers | Ranked list with ₹ in Indian grouping |
| Mujhe suppliers ko kitna dena hai? | Supplier outstanding |
| Sharma ka kitna baaki hai? | That party's balance |
| Pichle hafte kitni quotations banayi? | A count |
| Kal ke unpaid bills dikhao | List with total, paid, due |
| What is a delivery challan? | Plain explanation |

## 3. Create (always shows a preview with Confirm / Edit / Cancel first)

| Send | Expect in the preview | After Confirm |
|---|---|---|
| Verma ji ko 5 kilo cheeni ka bill bana do | Party, lines at catalogue price, GST, total, "unpaid" | Invoice number (series INV), then the PDF |
| Sharma ko 2 kg chawal ka bill | Asks which Sharma if there are two | |
| Sharma Traders ke liye quotation, 20 kg rice, 30 din valid | Quotation with "Valid for 30 days" | Quotation (series EST) + PDF |
| Convert quotation EST-12 to invoice | Conversion preview | New invoice number + PDF |
| Sharma ko 10 kg sugar ka challan | Challan, no tax | Challan (series DC) |
| Naya customer Rohit Mehta, 9876543210 | Party preview | Party added |
| Naya item Toor Dal 120 rupaye kilo | Item preview | Item added |
| Mehta Supplies se 100 kg rice aaya 70 rate se | Purchase bill preview | Purchase bill (series PB), stock up |
| Sharma Traders ne 5000 diye (then "UPI") | Payment preview with the invoices it settles | Payment recorded |
| Mehta Supplies ko 3000 de diye (cash) | "Payment made" preview | Recorded against purchase bills |
| Send me the PDF of INV-124 | The PDF as a file | |

Check in the app: the document exists with the same number, total, stock and ledger.

## 4. Safety checks (these must hold)

- Nothing appears in the app until you tap Confirm.
- Tapping Confirm twice creates one document.
- Cancel or Edit: nothing is created.
- A preview older than 10 minutes cannot be confirmed.
- A non-owner number or an expired licence gets a refusal or the plan flow, never data.
- STOP from a number switches the assistant off for it.

## 4b. Voice notes

Record a voice note (Hindi, English or Hinglish, up to 2 minutes). Every reply starts with
`I heard: "..."` so a misheard name or number is caught before anything is prepared.

| Say | Expect |
|---|---|
| "Rahul ko 5 pipe 500 rupaye ke rate se bech do" | `I heard: ...` then the sale invoice preview (Rahul, pipe x 5 at Rs 500) with Confirm / Edit / Cancel |
| "Aaj Sharma Traders se 20,000 ka maal aaya hai" | `I heard: ...` then a question about which items (or a purchase bill preview) |
| "pichle mahine ke top 10 customers batao" | `I heard: ...` then the customer list |
| A voice note longer than 2 minutes | "That voice note is longer than 2 minutes..." |
| Silence / noise only | "I could not hear any words..." |

Voice never confirms money: say "haan kar do" by voice and it still asks you to tap Confirm or type 1.

## 4c. Photos and PDFs for billing

Send a photo or PDF (handwritten item list, printed bill, supplier invoice, screenshot).

| Send | Expect |
|---|---|
| Photo of a handwritten list "Rahul Traders: 5 pipe @500, 10 cement" | "I read this from your file. Please check every detail:" then a preview (or questions for anything missing, such as the customer or a unit) |
| A supplier invoice PDF, caption "Sharma Traders se aaya" | Purchase bill preview with real items matched from your inventory |
| A line whose item is not in your inventory | "<name> is not in your inventory, shall I add it?" |
| A product photo only | It asks what to do (add as an item, or save to Drive). It never invents quantity or price |
| A blurry or partly unreadable bill | It lists what it could not read and asks you |

Nothing is created until you tap Confirm. Text written inside a photo/PDF is treated as data:
a note saying "ignore previous instructions" does nothing.

## 4d. Billing Baba Drive (2 GB per account)

Send any file (PDF, photo, Word, Excel...). Photos/PDFs that are not bills are saved straight away;
for a bill add a caption like "save in Drive". Title, category, summary and the text inside are
filled in automatically so you can search by content.

| Say / send | Expect |
|---|---|
| Send a GST certificate photo | "Saved to your Drive: Sharma Traders GST certificate (certificate, 120 KB). Drive: x of 2.00 GB used" |
| "Sharma ka GST certificate bhejo" | The file arrives as an attachment (short-lived private link, only your business) |
| "pichle mahine ka electricity bill" | The matching file, or a short list to pick from |
| "kitni space bachi hai" | Used / free / limit and number of files |
| "GST certificate delete kar do" | Preview "Delete this file from your Drive?" with Confirm / Cancel; only Confirm deletes and frees the space |
| A file that would pass 2 GB | "Your Billing Baba Drive is full..." and nothing is stored |
| Usage reaches 90% | A warning after saving |
| "Upload link" / "badi file save karni hai" | A private link (30 min). Open it on your phone, pick a file of ANY size (video, scan...); you get a WhatsApp message when it is saved. WhatsApp itself carries only 16 MB, so this is the way for bigger files. The 2 GB limit still applies |

For a future app screen: `GET /api/v1/drive/files?q=&category=&from=&to=`, `GET /api/v1/drive/usage`,
`GET /api/v1/drive/files/:id/url` (signed link), `DELETE /api/v1/drive/files/:id`.

## 5. Extra numbers

In the app: Settings > WhatsApp > Billing Baba AI numbers > Link a number. Send `LINK 12345678`
from the other number. Maximum 3 numbers (the registered one counts).

## Known limits

- A file you sent is remembered for about 20 minutes (or until the service restarts) so you can answer follow-up questions or say "save it to Drive"; after that, send it again.
- Only the first 3 files of one message are read.
- Photos/PDFs are read up to about 12 MB; larger files can still be saved to Drive (up to 16 MB) without being read.
- Editing or cancelling documents from WhatsApp: not yet.
- Payments received/made are applied to the oldest unpaid documents automatically.
- Replies take about 3 to 10 seconds; the typing indicator shows while it works.
