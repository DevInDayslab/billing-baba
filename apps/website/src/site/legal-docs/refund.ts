import { LEGAL, type LegalDoc } from '../legal-base';

const { entity, product, support } = LEGAL;

export const refund: LegalDoc = {
  slug: 'refund-policy',
  path: '/refund-policy',
  title: 'Refund and Cancellation Policy',
  short: 'How cancellations, refunds and plan changes work.',
  description:
    'Billing Baba’s refund and cancellation policy: when you can cancel, when a refund applies, how it is calculated, how to request one and how long it takes.',
  summary: [
    `You can ask for a full refund within ${LEGAL.refundWindowDays} days of your first purchase of a paid Plan.`,
    'After that, a Plan is generally non-refundable for the period already paid, and you keep access until it ends.',
    'Duplicate, failed or wrongly charged payments are always refunded.',
    `Approved refunds go back to the original payment method in ${LEGAL.refundProcessingDays}.`,
  ],
  sections: [
    {
      id: 'scope',
      title: 'Scope of this policy',
      body: [
        `This policy applies to paid Plans for ${product} bought directly from ${entity} through our website or apps. It forms part of our Terms of Use. If you bought through an app store or another reseller, their refund rules may apply in addition, and you may need to ask them for the refund.`,
        'We do not sell physical goods, so there is no shipping, delivery or return of goods.',
      ],
    },
    {
      id: 'how-plans-work',
      title: 'How Plans work',
      body: [
        `${product} is sold as a software Plan of a fixed duration (for example 1, 3, 6 or 12 months). The price, discount and duration are shown before you pay. Unless we clearly tell you otherwise at checkout, a Plan does not renew automatically and ends on its end date.`,
        'If we ever offer automatic renewal, we will tell you clearly before you pay, obtain your consent, remind you before each renewal as required, and let you cancel it before it is charged.',
      ],
    },
    {
      id: 'cancellation',
      title: 'Cancelling',
      body: [
        'You can stop using the Service at any time. Because Plans are for a fixed period and do not renew automatically, cancelling simply means you do not buy another Plan. Your current Plan stays active until the end of the period you paid for, and you keep full access until then.',
        `To close your account altogether, email ${support} from the address linked to your account. Before closing, export any records you want to keep. See our Privacy Policy for how closed accounts are handled.`,
      ],
    },
    {
      id: 'eligibility',
      title: 'When you are eligible for a refund',
      body: [
        {
          list: [
            `First-purchase refund. If you are not satisfied, you may ask for a full refund of your first purchase of a paid Plan within ${LEGAL.refundWindowDays} days of the purchase date. This applies once per account and per business.`,
            'Duplicate or wrongly charged payments. If you were charged more than once for the same Plan, charged the wrong amount, or charged without the Plan being activated, we will refund the extra, incorrect or failed amount in full, at any time you tell us, subject to reasonable verification.',
            'Service faults we cannot fix. If a material fault in the Service stops you from using it and we cannot resolve it within a reasonable time after you report it, you may be entitled to a refund or credit for the affected period, in proportion to the time you could not use the Service.',
            'Discontinuation. If we discontinue the Service, or a feature that was a material reason for your purchase, during a paid period, we will refund the unused part of your paid period on a pro-rata basis.',
            'Where the law requires. We will always honour any refund right you have under the Consumer Protection Act, 2019 or other law that cannot be excluded.',
          ],
        },
      ],
    },
    {
      id: 'non-refundable',
      title: 'What is not refundable',
      body: [
        {
          list: [
            `Renewals or additional Plans bought after your first ${LEGAL.refundWindowDays} days, for the period already paid, unless one of the situations above applies.`,
            'Partial use of a Plan, unused time on a Plan you chose to stop using, or a change of mind after the refund window.',
            'Dissatisfaction caused by features we have not released, or that were described as "coming soon" or as Beta Features.',
            'Problems caused by your devices, internet connection, operating system or third-party services, or by not installing updates.',
            'Charges by your bank, card issuer, wallet or payment provider that are outside our control.',
            'Results of AI-assisted features that you did not check, such as an extracted purchase bill with a wrong amount or tax rate.',
            'Plans suspended or terminated because of a breach of our Terms or Acceptable Use Policy.',
            'Plans bought using a promotion that was stated to be non-refundable at the time of sale, where the law allows.',
          ],
        },
      ],
    },
    {
      id: 'account-changes',
      title: 'Changing devices, users or account details',
      body: [
        'A Plan belongs to the account and business it was bought for. You can usually sign in on a new device, restore your data there and keep using your Plan without paying again. Moving a Plan to a different business, account or owner is not automatic: write to us and we will tell you whether we can do it. Changing your registered mobile number, email or business name does not affect the Plan, but we may ask you to verify your identity first.',
        'If you cannot use the Service because of a fault on our side that we are unable to fix within a reasonable time, we will extend your Plan for the time lost or, if we cannot, refund the unused part. This does not cover problems with your own device, network or third-party services.',
      ],
    },
    {
      id: 'how-calculated',
      title: 'How a refund is calculated',
      body: [
        'A refund is for the amount you actually paid for the Plan, including tax charged on it. If you bought a discounted multi-month Plan, you are refunded the discounted price you paid, not the list price.',
        'For a pro-rata refund, we divide the amount paid by the number of days in the Plan and refund the days not used or not available to you.',
        'Where a refund involves tax, we will issue the documents the tax law requires, such as a credit note.',
      ],
    },
    {
      id: 'upgrades',
      title: 'Changing or upgrading your Plan',
      body: [
        'You can buy a longer or additional Plan at any time. If we offer a credit for the unused part of your current Plan when you upgrade, we will show it at checkout. A change to a shorter or cheaper Plan takes effect when you next buy a Plan and does not reduce or refund the period you have already paid for, except as set out in this policy.',
      ],
    },
    {
      id: 'how-to-request',
      title: 'How to request a refund',
      body: [
        `Email ${support} from the address linked to your account with the subject "Refund request". Please include your registered mobile number or email, the date and amount of the payment, the payment reference or invoice number, and a short description of the reason. We may ask a few questions and may ask you to confirm you own the account.`,
        'Please make the request within the time limits above. Requests made later will be considered only for the situations that are not time-limited: duplicate or wrongly charged payments, service faults, discontinuation, and rights the law gives you.',
      ],
    },
    {
      id: 'processing',
      title: 'How long refunds take',
      body: [
        `We aim to review each request within 3 business days and to tell you the outcome by email. Approved refunds are issued to the original payment method and usually reach you within ${LEGAL.refundProcessingDays} after approval, depending on your bank or payment provider. We cannot speed up the time your bank takes to post a refund.`,
        'If a refund fails, for example because the original payment method is closed, we will contact you to arrange an alternative method in your name.',
      ],
    },
    {
      id: 'effect-of-refund',
      title: 'What happens to your account after a refund',
      body: [
        'When we refund a Plan in full, the Plan ends on approval and access to paid features may end. Where practical we will give you reasonable time to export Your Data. Data handling after closure is described in the Privacy Policy.',
      ],
    },
    {
      id: 'chargebacks',
      title: 'Chargebacks and disputes',
      body: [
        'If you have a concern about a charge, please contact us first so we can fix it quickly. If you start a chargeback or payment dispute for a charge that we have already refunded, or that we believe is valid, we may suspend the account while the dispute is open and give the payment provider the information needed to show that the charge was valid.',
        'We may refuse refunds to accounts that show abuse of this policy, such as repeated refund requests across accounts for the same business.',
      ],
    },
    {
      id: 'price-changes',
      title: 'Price changes and promotions',
      body: [
        'If we change the price of a Plan, the change applies only to purchases made after it takes effect. It never reduces, increases or changes the period of a Plan you have already paid for. Promotional prices are valid for the stated period only.',
      ],
    },
    {
      id: 'your-rights',
      title: 'Your statutory rights',
      body: [
        'Nothing in this policy limits any right you have under the Consumer Protection Act, 2019, the Consumer Protection (E-Commerce) Rules, 2020 or any other law that cannot be excluded.',
      ],
    },
    {
      id: 'contact',
      title: 'Contact',
      body: [
        `Questions about this policy? Write to ${support}. For complaints, see our Grievance Redressal page. Registered office: ${entity}, ${LEGAL.address}.`,
      ],
    },
  ],
};
