import { LEGAL, type LegalDoc } from '../legal-base';

const { entity, product, support, address } = LEGAL;

export const grievance: LegalDoc = {
  slug: 'grievance',
  path: '/grievance',
  title: 'Grievance Redressal',
  short: 'How to raise a complaint, who handles it and how fast we respond.',
  description:
    'How to raise a complaint or privacy concern with Billing Baba, who handles it, how quickly we respond, and where to escalate if you are not satisfied.',
  summary: [
    'Write to our Grievance Officer at the address below with the subject "Grievance".',
    `We acknowledge complaints within ${LEGAL.grievanceAckHours} hours.`,
    `We aim to resolve them within ${LEGAL.grievanceResolveDays} days, or a shorter period if the law requires.`,
    'If you are still not satisfied, you can approach the relevant authority.',
  ],
  sections: [
    {
      id: 'purpose',
      title: 'Purpose',
      body: [
        `${entity}, which operates ${product}, is committed to handling complaints fairly and promptly. This page explains how to raise a grievance about the Service, about how your personal data is handled, or about content or conduct on the Service, and what to expect. It is published in line with the Information Technology Act, 2000, the rules made under it, the Digital Personal Data Protection Act, 2023 and the Consumer Protection (E-Commerce) Rules, 2020.`,
      ],
    },
    {
      id: 'officer',
      title: 'Grievance Officer',
      body: [
        'Our Grievance Officer is the person responsible for receiving and resolving grievances.',
        {
          table: {
            head: ['Detail', 'Information'],
            rows: [
              ['Designation', `Grievance Officer, ${product}`],
              ['Name', 'Naitik Shah'],
              ['Phone', '+91 79870 16325'],
              ['Company', entity],
              ['Email', `${support} (subject line "Grievance")`],
              ['Registered office', address],
              ['GSTIN', LEGAL.gstin],
              ['Working hours', 'Monday to Saturday, 10:00 to 18:00 IST, excluding public holidays'],
            ],
          },
        },
        'You can also write to us by post at the registered office. Email is the fastest way to reach us.',
      ],
    },
    {
      id: 'what-it-covers',
      title: 'What you can raise',
      body: [
        {
          list: [
            'Problems with the Service, your account, a Plan, a payment or a refund that you have not been able to resolve through support.',
            'Concerns about how we collect, use, share, store or delete your personal data, and requests to exercise your rights under the DPDP Act.',
            'Reports of unlawful, infringing or abusive content, misuse of a shared invoice link, or misuse of the Service by another user.',
            'Any other complaint about our conduct.',
          ],
        },
      ],
    },
    {
      id: 'how-to-file',
      title: 'How to file a grievance',
      body: [
        'Please include the following so that we can help quickly:',
        {
          list: [
            'your name, and the mobile number or email address linked to your account;',
            'a clear description of the issue, with dates, amounts, screenshots, invoice or payment reference numbers, and links where relevant;',
            'what outcome you are looking for; and',
            'for a privacy request, which right you want to exercise and which data it concerns.',
          ],
        },
        'We may ask you to verify your identity before we act on a request about an account or personal data.',
      ],
    },
    {
      id: 'timelines',
      title: 'What happens next',
      body: [
        {
          table: {
            head: ['Step', 'What we do', 'When'],
            rows: [
              ['1. Acknowledge', 'We confirm that we have received your grievance and give you a reference', `Within ${LEGAL.grievanceAckHours} hours`],
              ['2. Investigate', 'We review the facts, may ask you for more information, and speak to the teams involved', 'Starts immediately'],
              ['3. Resolve', 'We tell you the outcome and any action we are taking', `Within ${LEGAL.grievanceResolveDays} days of receiving the grievance`],
              ['4. Follow up', 'If more time is needed we tell you why and when to expect an outcome', 'Before the resolution date'],
            ],
          },
        },
        'For requests to remove content that we are required by law to act on faster, such as certain unlawful content, we will act within the time the law requires.',
      ],
    },
    {
      id: 'privacy-requests',
      title: 'Privacy and data requests',
      body: [
        `You can use the same address to ask to access, correct or delete your personal data, to withdraw consent, to nominate a person to exercise your rights, or to raise a concern about how your data is handled. See our Privacy Policy for your rights and how we respond. If your request is about data that a business has stored about you in ${product}, we may direct you to that business, as it is responsible for that data.`,
      ],
    },
    {
      id: 'unlawful-content',
      title: 'Reporting unlawful content or misuse',
      body: [
        `If you believe content shared through the Service, such as an invoice link, is unlawful, infringes your rights or is being misused, email ${support} with the subject "Content report". Include the link or location, what is wrong and why, and your contact details. We will review it and take appropriate action under our Acceptable Use Policy and the law, which may include removing access to the content.`,
      ],
    },
    {
      id: 'escalation',
      title: 'If you are not satisfied',
      body: [
        'If you are not satisfied with our response, or do not receive one within the time stated, you may:',
        {
          list: [
            'approach the Data Protection Board of India for personal-data matters, as applicable under the provisions in force;',
            'approach the consumer commission with jurisdiction under the Consumer Protection Act, 2019, or call the National Consumer Helpline on 1915; or',
            'approach any other court, tribunal or authority that has jurisdiction.',
          ],
        },
        'Our Terms of Use also set out how disputes with us are resolved.',
      ],
    },
    {
      id: 'records',
      title: 'Records and confidentiality',
      body: [
        'We keep a record of each grievance and how it was resolved, treat it confidentially, and use your information only to handle the grievance, comply with the law and improve our service.',
      ],
    },
  ],
};
