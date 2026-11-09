import { LEGAL, type LegalDoc } from '../legal-base';

const { product, support } = LEGAL;

export const acceptableUse: LegalDoc = {
  slug: 'acceptable-use',
  path: '/acceptable-use',
  title: 'Acceptable Use Policy',
  short: 'What you can and cannot do with the Service.',
  description:
    'The rules for using Billing Baba responsibly: no false invoices, no tax evasion, no spam, and no abuse of the service, other users or our systems.',
  summary: [
    'Use Billing Baba for real business records and lawful purposes only.',
    'Do not create false or misleading invoices, or use the Service to evade tax or launder money.',
    'Only message people who have given you the right to contact them.',
    'Do not attack, overload, scrape or reverse engineer the Service.',
    'Breaking these rules can lead to suspension or termination.',
  ],
  sections: [
    {
      id: 'purpose',
      title: 'Purpose and scope',
      body: [
        `This Acceptable Use Policy ("AUP") sets the rules for using ${product}. It is part of our Terms of Use and applies to you and to every Authorised User, and to all content, messages and activity under your account. We update it from time to time, and the latest version applies.`,
      ],
    },
    {
      id: 'lawful-use',
      title: 'Use the Service lawfully',
      body: [
        'You must use the Service only for lawful business purposes and in line with all Applicable Law. You must not use it to:',
        {
          list: [
            'create, issue or store false, misleading, back-dated, fictitious or duplicate invoices, bills, credit notes, challans or other records;',
            'claim input tax credit or any benefit you are not entitled to, to under-report income or tax, or to help anyone else evade tax;',
            'launder money, finance terrorism, deal in prohibited or unlawful goods or services, or conduct fraud, scams or deceptive practices;',
            'violate any sanction, export-control, licensing or trade restriction that applies to you; or',
            'do anything that would cause us to break the law.',
          ],
        },
      ],
    },
    {
      id: 'prohibited-content',
      title: 'Prohibited content',
      body: [
        'You must not upload, store or share content in or through the Service that:',
        {
          list: [
            'is unlawful, defamatory, obscene, harassing, threatening, hateful or discriminatory;',
            'infringes any intellectual-property, privacy, publicity or other right of any person;',
            'contains personal data you have no right to collect or use, including personal data of children collected in breach of law;',
            'contains malware, viruses or code designed to damage, disrupt or gain unauthorised access to any system; or',
            'impersonates a person or organisation or misrepresents your identity or affiliation.',
          ],
        },
      ],
    },
    {
      id: 'messaging',
      title: 'Messaging, reminders and communications',
      body: [
        'When you use the Service to send invoices, reminders or other messages by WhatsApp, SMS, email or any other channel:',
        {
          list: [
            'only contact people with whom you have a genuine business relationship and who have given you the right to contact them;',
            'do not send spam, bulk unsolicited messages, harassing, threatening or deceptive messages, or messages that pressure or shame people over payments;',
            'identify yourself and your business accurately, and respect requests to stop;',
            'comply with the terms and policies of the messaging provider and with applicable telecom, anti-spam and consumer-protection rules, including registration and consent requirements; and',
            'do not use the Service to send messages that are not related to your business dealings.',
          ],
        },
        'You are solely responsible for the content and recipients of the messages you send.',
      ],
    },
    {
      id: 'protect-the-service',
      title: 'Protect the Service and other users',
      body: [
        'You must not:',
        {
          list: [
            'attempt to gain unauthorised access to the Service, to other accounts, or to our or our providers’ systems or networks;',
            'probe, scan or test the vulnerability of the Service, or breach or bypass any security or authentication measure, without our prior written permission;',
            'interfere with or disrupt the Service, including by overloading it, sending excessive requests, or introducing malware;',
            'access the Service by automated means, such as bots, scrapers or crawlers, other than through interfaces we provide;',
            'bypass, disable or tamper with usage limits, licence checks, rate limits or access controls;',
            'reverse engineer, decompile, disassemble or copy the software, or use it to build or train a competing product; or',
            'resell, sublicense, white-label or share access to the Service beyond your own business and Authorised Users.',
          ],
        },
      ],
    },
    {
      id: 'accounts',
      title: 'Accounts and access',
      body: [
        {
          list: [
            'Keep your login details and one-time passwords confidential and do not share one account between unrelated businesses.',
            'Invite team members through the Service rather than sharing credentials.',
            'You are responsible for what your Authorised Users do, and for removing access when it is no longer needed.',
            'Do not create accounts using false information, or create accounts to avoid a suspension or a limit.',
          ],
        },
      ],
    },
    {
      id: 'responsible-disclosure',
      title: 'Reporting security issues responsibly',
      body: [
        `We welcome reports of security vulnerabilities. Please email ${support} with details, and give us a reasonable time to investigate and fix the issue before you disclose it publicly. When testing, only use your own account and data, do not access, change or delete data that is not yours, do not degrade the Service, and do not use social engineering or physical attacks. Good-faith research that follows these rules will not be treated as a breach of this policy.`,
      ],
    },
    {
      id: 'our-rights',
      title: 'Monitoring and our rights',
      body: [
        'We do not routinely monitor the content of Your Data. We may investigate suspected breaches of this policy and may access or disclose information when we reasonably believe it is necessary to enforce this policy or our Terms, to protect the Service or others, or to comply with law or a lawful request from an authority.',
        'We may remove content, restrict features, suspend or terminate accounts, and report unlawful activity to the authorities. We do not have to monitor the Service, and we are not responsible for content or conduct of users.',
      ],
    },
    {
      id: 'enforcement',
      title: 'What happens if you break these rules',
      body: [
        'Depending on the seriousness of the breach, we may issue a warning, ask you to fix the problem, remove content, suspend or limit your access, or terminate your account, with or without notice where there is a risk to others, to the Service or where the law requires it. Termination for breach of this policy does not entitle you to a refund. We may also pursue any other remedy the law allows.',
      ],
    },
    {
      id: 'reporting',
      title: 'Reporting misuse',
      body: [
        `If you see misuse of the Service, such as spam sent through it or a fake invoice link, tell us at ${support} with as much detail as you can. For complaints about content or conduct, see our Grievance Redressal page.`,
      ],
    },
    {
      id: 'changes',
      title: 'Changes to this policy',
      body: [
        `We may update this policy as the Service and the law change. This version (${LEGAL.version}) is effective from ${LEGAL.effective}.`,
      ],
    },
  ],
};
