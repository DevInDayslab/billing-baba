import { LEGAL, type LegalDoc } from '../legal-base';

const { entity, product, support, address } = LEGAL;

export const privacy: LegalDoc = {
  slug: 'privacy',
  path: '/privacy',
  title: 'Privacy Policy',
  short: 'What we collect, why we collect it, who sees it and your rights.',
  description:
    'How Billing Baba collects, uses, shares, stores and protects personal data, with your rights under the Digital Personal Data Protection Act, 2023 and how to exercise them.',
  summary: [
    'Your business data is stored on your own device first and backed up to the cloud when you are online.',
    'We do not sell your personal data and we do not show advertising based on it.',
    'When you upload a purchase bill or look up a barcode, the file or number is processed by an AI service (Google Gemini) to fill in the fields. You always review the result.',
    'We share data only with the service providers needed to run Billing Baba, with people you choose, or when the law requires it.',
    'You can ask to access, correct or delete your data, withdraw consent, or make a complaint at any time.',
    'For the data about your own customers that you keep in Billing Baba, you decide how it is used and we act on your instructions.',
  ],
  sections: [
    {
      id: 'about-this-policy',
      title: 'About this policy',
      body: [
        `This Privacy Policy explains how ${entity}, with its registered office at ${address} ("we", "us" or "our"), collects, uses, shares, stores and protects personal data when you use ${product}, including our website at billingbaba.com, our apps for Windows, macOS, Android and iOS, and our cloud backup and synchronisation services (together, the "Service").`,
        'It is written to meet the requirements of the Digital Personal Data Protection Act, 2023 ("DPDP Act"), the Information Technology Act, 2000 and the rules under them, and it should be read together with our Terms of Use. Capitalised terms not defined here have the meaning in the Terms.',
        'By using the Service and, where we ask for it, by giving your consent, you agree to the handling of your personal data as described here. If you do not agree, please do not use the Service.',
      ],
    },
    {
      id: 'roles',
      title: 'Our role: Data Fiduciary and Data Processor',
      body: [
        {
          list: [
            `Data Fiduciary: for the personal data of the people who sign up for and use ${product} (account holders and their Authorised Users), such as name, mobile number, email and usage information, we decide why and how it is processed. We are the "Data Fiduciary" under the DPDP Act for that data.`,
            `Data Processor: for the personal data of your own customers, suppliers, staff and contacts that you store in ${product} (for example a customer’s name, phone number, address and balance), you decide why and how it is used. You are the Data Fiduciary and we process that data on your behalf and on your instructions as a "Data Processor". Our Data Processing Addendum sets out those terms.`,
          ],
        },
        'This policy covers both, and says which role applies to each kind of data.',
      ],
    },
    {
      id: 'data-we-collect',
      title: 'Personal data we collect',
      body: [
        'We collect only the personal data we need to provide and secure the Service. The table below lists the categories, examples and why we need them.',
        {
          table: {
            head: ['Category', 'Examples', 'Why we need it'],
            rows: [
              ['Account and identity', 'Name, mobile number, email address, password or one-time-password verification, business name, GSTIN and address you enter', 'To create and secure your account, verify it is you, and issue invoices for your Plan'],
              ['Business records you create', 'Items, parties, invoices, purchases, payments, expenses, bank and ledger entries, reports, notes, images and attachments', 'To provide the Service: storing, backing up and synchronising your records across your devices'],
              ['Customer and supplier data you store', 'Names, phone numbers, addresses, GSTIN, balances and transaction history of your parties', 'To provide the Service on your instructions (we act as your Data Processor)'],
              ['Team and access data', 'Names and contact details of people you invite, roles and permissions, invitation status', 'To let your team work in your business and to control who can see what'],
              ['Device and technical data', 'Device type, operating system, app version, and server logs such as IP address, request time and error records', 'To run, secure and fix the Service, prevent abuse, and support you'],
              ['Files you upload for AI features', 'Purchase-bill images or PDFs you upload, the fields extracted from them, and barcode numbers you look up', 'To fill in purchase entries and product details for you. See "AI-assisted features" below'],
              ['Payment information', 'Plan, amount, date, payment status and reference numbers', 'To process payments, issue invoices and handle refunds. Card, UPI and bank details are handled by our payment providers and are not stored by us'],
              ['Communications', 'Messages and files you send to support, feedback, survey responses', 'To respond to you, resolve issues and improve the Service'],
              ['Website data', 'IP address, browser type, pages visited, referring page', 'To deliver and secure our website, as explained in our Cookie Policy'],
            ],
          },
        },
        'We do not intentionally collect sensitive categories of personal data such as health, biometric or religious information, and we ask you not to put them into free-text fields. We do not collect your precise location.',
      ],
    },
    {
      id: 'how-we-collect',
      title: 'How we collect it',
      body: [
        {
          list: [
            'Directly from you when you register, sign in, use the app, invite someone, contact support, or buy a Plan.',
            'Automatically from your device and app when you use the Service, such as app version and server logs.',
            'From others: from your team members when they use your business, and from payment providers that confirm a payment.',
          ],
        },
        'Because the Service is offline-first, most of your business data is created and stored on your device. It reaches our servers only when you sync or back up while online.',
      ],
    },
    {
      id: 'purposes',
      title: 'Why we use your personal data',
      body: [
        'We process personal data only for specific, lawful purposes:',
        {
          list: [
            'To create and manage your account, authenticate you, and keep your account secure.',
            'To provide the Service you asked for: storing, backing up, synchronising, restoring and sharing your records, generating documents and reports, and enabling team access.',
            'To process payments, issue invoices and receipts, and handle cancellations and refunds.',
            'To provide customer support and respond to your requests and complaints.',
            'To send service communications, such as verification codes, security alerts, receipts, notices about changes to the Service or our policies, and replies to your queries.',
            'To protect the Service, detect and prevent fraud, abuse and security incidents, and enforce our Terms.',
            'To maintain, troubleshoot and improve the Service, including by analysing aggregated or de-identified information.',
            'To comply with legal obligations, respond to lawful requests from authorities, and establish, exercise or defend legal claims.',
          ],
        },
        'We will not use your personal data for a purpose that is incompatible with the purposes above without telling you and, where the law requires it, getting your consent first.',
      ],
    },
    {
      id: 'lawful-basis-consent',
      title: 'Basis for processing and your consent',
      body: [
        'We process personal data on the basis of your consent, or for the "certain legitimate uses" the DPDP Act allows, such as to give you something you have voluntarily asked for and have shared your data for, to meet a legal obligation, to respond to a medical emergency or a threat to life, or for employment purposes.',
        'Where we rely on consent, it will be free, specific, informed, unconditional and unambiguous, and given by a clear affirmative action. We will tell you what data and purpose it covers, how you can withdraw it, and how to complain. You can withdraw consent at any time as easily as you gave it, by emailing ' +
          support +
          ' or using the settings in the app where available. Withdrawing consent does not affect processing done before withdrawal, but we may no longer be able to provide features that depend on the data.',
        'You may also use a Consent Manager registered under the DPDP Act to give, manage, review and withdraw consent, once that framework is operational.',
      ],
    },
    {
      id: 'app-permissions',
      title: 'Permissions the apps may request',
      body: [
        'On mobile and desktop the apps may ask for permission to use certain device features. Each is optional and used only for the feature described, and you can turn it off in your device settings, although the related feature may then not work.',
        {
          table: {
            head: ['Permission', 'What it is used for'],
            rows: [
              ['Camera', 'Scanning barcodes and taking photos of items, parties or documents that you choose to add'],
              ['Contacts', 'Importing contacts from your phone into your parties list, only the ones you select'],
              ['Google account (Contacts)', 'If you choose to import from Google Contacts, you sign in with Google and allow read access to your contacts. We use it only to import the contacts you select'],
              ['Photos, files and storage', 'Attaching images and documents to your records, and saving or sharing exported files and invoices'],
              ['Notifications', 'Showing alerts such as low stock, due payments and reminders, and service notices'],
              ['Network access', 'Backing up and synchronising your data, using AI features, and checking for updates when you are online'],
            ],
          },
        },
        'If we add a new permission or a new use for an existing one, we will explain it in the app before asking.',
      ],
    },
    {
      id: 'messaging',
      title: 'Messaging, sharing and notifications',
      body: [
        'The Service can help you share invoices and send payment reminders to your customers. For WhatsApp, SMS and similar channels, the app opens your own messaging app with the text already filled in, and you send it from your own account or number. The message then travels through that messaging service under its own terms and privacy policy, not through us. You are responsible for having the right to contact the recipient.',
        'When you share an invoice as a link, anyone who has the link can open that invoice, which may contain your customer’s name, items, amounts and your business details. Share links only with people who should see the invoice.',
        'If we introduce an assistant or other feature that lets you work through a messaging app, we will describe in advance what data it uses and how, and update this policy before it launches.',
      ],
    },
    {
      id: 'ai-features',
      title: 'AI-assisted features',
      body: [
        `${product} uses artificial intelligence to save you typing. Today this covers two features.`,
        {
          list: [
            'Purchase-bill upload: when you upload a photo, image or PDF of a purchase bill or supplier invoice (JPG, PNG or PDF, up to 5 MB), the file is sent securely to an AI model run by Google (Gemini). It reads the document and returns the supplier, invoice number, date, items, taxes and totals, which the app uses to fill in a purchase entry for you.',
            'Barcode lookup: when you scan or enter a barcode number for a product that is not yet in your items, only that number is sent to the same AI service, which suggests details such as a name, category, HSN code, MRP and tax rate.',
          ],
        },
        'What this means for your data:',
        {
          list: [
            'We send only what is needed for the request, and use the result only to give you the feature you asked for.',
            'The extracted fields are suggestions. Nothing is saved to your books until you review and confirm the entry. Please check every field, as AI can misread a document.',
            'We do not use your uploaded documents to build advertising profiles, and we do not sell them.',
            'We do not use your uploaded documents to train AI models, and our arrangement with the provider is meant to keep it that way. If that ever changes, we will tell you first and, where the law requires it, ask for your consent.',
            'A bill you upload can contain personal data, such as a supplier’s name, phone number, address and GSTIN. You are responsible for having the right to upload it. Please do not upload documents you are not entitled to share.',
            'If you do not want to use AI, you can enter purchases manually. The rest of the Service works the same.',
          ],
        },
        'Google processes the data under its own terms for its AI services and acts as our service provider for this feature. We may use a different provider in future, and will keep this policy up to date when we do.',
      ],
    },
    {
      id: 'team-access',
      title: 'Who at your business can see what',
      body: [
        'If you invite employees or other team members, the owner of the business decides who gets access and with what role. People you invite can see and change the business data their role allows, and their actions may be recorded against their name. The owner is responsible for the people they invite, and for removing access when someone leaves.',
        'Within our company, only people who need access to run, secure or support the Service can reach production systems, and they are bound by confidentiality. We look at your business data only when needed to fix a problem you ask us to look at, to keep the Service secure, or to comply with the law.',
      ],
    },
    {
      id: 'backups-sync',
      title: 'Backup, sync and export files',
      body: [
        'Your records are kept on your device first. When you are online, they are backed up and synchronised to our cloud servers so that you can use other devices and recover your data. You can also export a backup file (.biba) and other exports. These files hold your business data in readable form, so please keep them somewhere safe and do not share them with people who should not see your data. We cannot delete a file you have saved on your own device or storage.',
      ],
    },
    {
      id: 'sharing',
      title: 'Who we share personal data with',
      body: [
        'We do not sell your personal data, and we do not share it with advertisers. We share it only in the following ways, and only as much as needed.',
        {
          table: {
            head: ['Recipient', 'What and why'],
            rows: [
              ['Service providers (processors) acting for us', 'Cloud hosting and storage, databases, one-time-password delivery, email delivery, payment processing and customer-support tools. They may use the data only to provide their service to us, and are bound by confidentiality and security obligations'],
              ['AI service provider', 'Google (Gemini) receives the purchase-bill file you upload, or a barcode number you look up, to return the extracted fields or product details. See "AI-assisted features"'],
              ['Your team members', 'People you invite can see the business data their role allows'],
              ['People you choose to share with', 'Anyone you send an invoice, report or link to, and the messaging channel that delivers it'],
              ['Professional advisers', 'Our lawyers, auditors and insurers, under confidentiality, where needed'],
              ['Authorities and courts', 'Government, regulators, law-enforcement bodies and courts, where the law requires it or to protect rights, safety or the security of the Service'],
              ['Successors', 'A buyer or successor in a merger, acquisition, reorganisation or sale of assets, who must honour this policy or tell you before any change'],
            ],
          },
        },
        'Where we give data to a service provider, we remain responsible for it and require the provider to protect it and use it only on our instructions.',
      ],
    },
    {
      id: 'sub-processors',
      title: 'Service providers and sub-processors',
      body: [
        'We use carefully selected providers for infrastructure and operations, including cloud hosting, payment processing (Razorpay) and AI processing (Google). We choose providers that offer appropriate security, and we put contracts in place that require them to protect personal data. We can give you the categories of providers we use on request, and we will keep the list current as it changes.',
      ],
    },
    {
      id: 'international-transfers',
      title: 'Where your data is stored and transferred',
      body: [
        'Your business data lives on your own devices and, when you back up, on cloud servers run by our infrastructure providers. Those servers may be located in India or in other countries. The DPDP Act permits transfer of personal data outside India except to countries the Government of India restricts by notification. We will not transfer personal data to a restricted country, and we require our providers to protect data to a standard appropriate to the transfer.',
      ],
    },
    {
      id: 'account-deletion',
      title: 'Closing your account and deleting data',
      body: [
        `You can ask us to close your account and delete your data at any time by emailing ${support} from the number or email linked to your account. We may verify your identity first. After closure we delete or anonymise your cloud data within a reasonable period (we aim for 90 days), except what we must keep by law, for tax and accounting, or to deal with a dispute. Copies on your own devices and exported files stay with you until you remove them.`,
      ],
    },
    {
      id: 'retention',
      title: 'How long we keep personal data',
      body: [
        'We keep personal data only for as long as needed for the purpose it was collected for, unless the law requires us to keep it longer. We delete or anonymise it when the purpose has ended and there is no legal reason to keep it.',
        {
          table: {
            head: ['Data', 'How long we keep it'],
            rows: [
              ['Account and business data', 'While your account is active. After you close it, we delete or anonymise it within a reasonable period (we aim for 90 days), subject to the exceptions below'],
              ['Invoices and payment records for your Plan', 'For as long as tax, accounting and company laws require us to keep them'],
              ['Support messages', 'Typically up to 3 years after the matter is closed, to handle follow-up and disputes'],
              ['Security and diagnostic logs', 'Typically up to 12 months, unless needed longer to investigate an incident'],
              ['Backups', 'For a limited period after deletion until they are overwritten in the normal cycle'],
              ['Data needed for legal claims or investigations', 'Until the matter is resolved and any limitation period has ended'],
            ],
          },
        },
        'Because the apps keep a copy of your data on your devices, deleting your cloud account does not delete data stored on your own devices. You are responsible for removing it there.',
      ],
    },
    {
      id: 'security',
      title: 'How we protect personal data',
      body: [
        'We take reasonable security safeguards to protect personal data against unauthorised access, disclosure, alteration, loss and destruction, such as encryption of data in transit, access controls based on role and need, authentication, and logging of access to our systems. We require our providers to apply appropriate safeguards.',
        'No system is perfectly secure, and we cannot guarantee absolute security. You can help by keeping your devices, operating system and the app up to date, protecting your login details and one-time passwords, locking your devices, and removing access for people who no longer need it.',
      ],
    },
    {
      id: 'breach',
      title: 'Personal data breaches',
      body: [
        'If a personal-data breach occurs, we will investigate and contain it, and we will notify the Data Protection Board of India and affected people in the manner and within the time the law requires. If a breach affects data we process for you as your Data Processor, we will notify you without undue delay so that you can meet your own obligations.',
        `Please report any suspected security incident or vulnerability to ${support}.`,
      ],
    },
    {
      id: 'your-rights',
      title: 'Your rights',
      body: [
        'Under the DPDP Act, you have the following rights regarding your personal data:',
        {
          list: [
            'Right to information and access: to obtain a summary of the personal data we process about you and the processing activities, and the identities of other fiduciaries and processors we have shared it with and a description of the data shared.',
            'Right to correction and completion: to correct inaccurate or misleading data, complete incomplete data and update data that is out of date.',
            'Right to erasure: to ask us to erase personal data we hold about you, unless retention is necessary for the purpose it was collected for or to comply with law.',
            'Right to withdraw consent: to withdraw any consent you have given, at any time.',
            'Right of grievance redressal: to have your complaint heard and resolved, as described on our Grievance Redressal page.',
            'Right to nominate: to nominate another person to exercise your rights in the event of your death or incapacity.',
          ],
        },
        `To exercise a right, email ${support} from the address or number linked to your account and tell us what you want. We may need to verify your identity, and we may ask for more details to locate your data. We will respond within the time required by law. If you are not satisfied, you can complain to us and then to the Data Protection Board of India, as applicable under the provisions in force.`,
        'If your request concerns data about your customers that you keep in the Service, we may refer the person to you because you are the Data Fiduciary for that data.',
      ],
    },
    {
      id: 'your-duties',
      title: 'Your duties as a user',
      body: [
        'The DPDP Act also places duties on you. You must comply with applicable law, must not impersonate another person, must not suppress material information when giving your data, must not register a false or frivolous grievance or complaint, and must give only verifiably authentic information when exercising a right. Breaking these duties can have consequences under the law.',
      ],
    },
    {
      id: 'children',
      title: 'Children',
      body: [
        'The Service is for businesses and is not directed to anyone under 18. We do not knowingly collect personal data of a child, and we do not track or target children. If you are a parent or guardian and believe a child has given us personal data, contact us and we will delete it. Where the law requires verifiable parental consent to process a child’s data, we will obtain it before processing.',
      ],
    },
    {
      id: 'cookies-tracking',
      title: 'Cookies and tracking',
      body: [
        'Our website’s use of cookies and similar technologies, including third-party fonts and content delivery, is explained in our Cookie Policy. We do not use advertising or cross-site tracking cookies. We do not respond to "Do Not Track" signals because we do not track users across sites.',
      ],
    },
    {
      id: 'third-party-links',
      title: 'Third-party links and services',
      body: [
        'Our website and apps may link to websites or services run by others, such as app stores or our parent company. We do not control them and are not responsible for their privacy practices. Please read their policies before you give them personal data.',
      ],
    },
    {
      id: 'changes',
      title: 'Changes to this policy',
      body: [
        `We may update this policy as the Service or the law changes. We will post the new version here with a new date and version number and, for material changes, notify you in the app or by email before they take effect where possible. Your continued use of the Service after the effective date means you accept the update, but where the law requires fresh consent, we will ask for it. This version (${LEGAL.version}) is effective from ${LEGAL.effective}.`,
      ],
    },
    {
      id: 'contact',
      title: 'Contact, grievances and the Data Protection Board',
      body: [
        `For privacy questions, to exercise your rights or to make a complaint, write to our Grievance Officer at ${support} with the subject "Privacy". Our Grievance Redressal page explains the process and timelines.`,
        `If you are not satisfied with our response, you may approach the Data Protection Board of India, as applicable under the provisions in force, or any other authority with jurisdiction. ${product} is operated by ${entity}, ${address}.`,
      ],
    },
  ],
};
