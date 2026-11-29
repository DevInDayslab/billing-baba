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

## 5. Extra numbers

In the app: Settings > WhatsApp > Billing Baba AI numbers > Link a number. Send `LINK 12345678`
from the other number. Maximum 3 numbers (the registered one counts).

## Known limits

- Voice notes, photos and PDFs sent to the assistant: not yet.
- Editing or cancelling documents from WhatsApp: not yet.
- Payments received/made are applied to the oldest unpaid documents automatically.
- Replies take about 3 to 10 seconds; the typing indicator shows while it works.
