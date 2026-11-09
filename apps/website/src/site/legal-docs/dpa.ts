import { LEGAL, type LegalDoc } from '../legal-base';

const { entity, product, support, address, city, state } = LEGAL;

export const dpa: LegalDoc = {
  slug: 'dpa',
  path: '/dpa',
  title: 'Data Processing Addendum',
  short: 'How we process the data about your customers on your behalf.',
  description:
    'The terms under which Billing Baba processes personal data about your customers, suppliers and staff on your behalf, including security, sub-processors, breaches and deletion.',
  summary: [
    'You are the Data Fiduciary for the data about your customers that you keep in Billing Baba. We are your Data Processor.',
    'We process it only on your documented instructions to provide the Service.',
    'We keep it confidential, secure it, and help you meet your own obligations.',
    'We tell you without undue delay about a breach affecting your data, and delete or return the data when the Service ends.',
  ],
  sections: [
    {
      id: 'about',
      title: 'About this Addendum',
      body: [
        `This Data Processing Addendum ("DPA") applies when ${entity} ("we", "us"), the operator of ${product}, processes Customer Personal Data on behalf of a customer of the Service ("you"). It forms part of the Terms of Use and applies for as long as we process that data. If this DPA conflicts with the Terms about the handling of Customer Personal Data, this DPA prevails on that point.`,
        'Terms used here but not defined have the meaning given in the Terms of Use or in the Digital Personal Data Protection Act, 2023 ("DPDP Act"). "Customer Personal Data" means personal data about your customers, suppliers, staff and other individuals that you or your Authorised Users store in the Service.',
      ],
    },
    {
      id: 'roles',
      title: 'Roles of the parties',
      body: [
        'For Customer Personal Data, you are the Data Fiduciary and we are your Data Processor. You decide the purposes and means of processing. We process the data only to provide the Service to you and as described here.',
        'For the personal data of your account holders and Authorised Users that we collect for our own purposes, such as account management, security and billing, we are the Data Fiduciary and our Privacy Policy applies instead of this DPA.',
      ],
    },
    {
      id: 'scope',
      title: 'Subject matter and details of processing',
      body: [
        {
          table: {
            head: ['Item', 'Description'],
            rows: [
              ['Subject matter', `Providing the ${product} Service: storing, backing up, synchronising and displaying your records`],
              ['Duration', 'For the term of your use of the Service and the retention and deletion period in this DPA'],
              ['Nature of processing', 'Hosting, storage, transmission, backup, restoration, synchronisation, display, export and deletion, and, when you use them, AI-assisted extraction of uploaded purchase bills and barcode lookup'],
              ['Types of personal data', 'Names, phone numbers, addresses, email addresses, GSTIN and tax identifiers, balances, transaction history, notes, images and attachments that you choose to enter'],
              ['Categories of individuals', 'Your customers, suppliers, staff, contacts and other people whose data you store'],
            ],
          },
        },
      ],
    },
    {
      id: 'your-instructions',
      title: 'Your instructions and responsibilities',
      body: [
        'We will process Customer Personal Data only on your documented instructions, which are given by these Terms, your configuration and use of the Service, and any further written instruction that is consistent with the Service. We will tell you if we believe an instruction breaches Applicable Law, and we may suspend the related processing until you confirm or change it.',
        'You are responsible for ensuring that you have a lawful basis to process Customer Personal Data and to give it to us, that you have given any notice and obtained any consent the law requires, that the data is accurate, and that your use of the Service complies with Applicable Law.',
      ],
    },
    {
      id: 'confidentiality',
      title: 'Confidentiality and personnel',
      body: [
        'We do not sell Customer Personal Data, do not use it for advertising, do not use it to train AI models, and do not use it for any purpose other than providing the Service to you, keeping it secure, meeting our legal duties and as this DPA allows. We make sure that people who have access to Customer Personal Data are bound by confidentiality obligations, are trained on handling personal data, and access it only as needed to provide the Service or as the law requires.',
      ],
    },
    {
      id: 'security',
      title: 'Security',
      body: [
        'We maintain reasonable technical and organisational safeguards appropriate to the risk, to protect Customer Personal Data against unauthorised or accidental access, disclosure, alteration, loss or destruction. Depending on the Service and the risk, these may include:',
        {
          list: [
            'encryption of data in transit;',
            'authentication and access controls based on role and need;',
            'logging and monitoring of access to systems that hold personal data;',
            'separation of customer data and restricted production access;',
            'regular backups and a process to restore from them; and',
            'procedures for identifying, containing and responding to security incidents.',
          ],
        },
        'You are responsible for the security of your own devices, networks and credentials and for configuring access for your Authorised Users appropriately.',
      ],
    },
    {
      id: 'sub-processors',
      title: 'Sub-processors',
      body: [
        'You authorise us to engage sub-processors, such as cloud hosting and storage, one-time-password and email delivery, payment processing (for example Razorpay), and AI processing (Google Gemini, used only when you upload a purchase bill or look up a barcode), to process Customer Personal Data to provide the Service. We will bind each sub-processor by written contract to data-protection obligations that are no less protective than those in this DPA, and we remain responsible for their performance of those obligations.',
        `We will keep a list of the categories of sub-processors we use and will give it to you on request at ${support}. We will tell you about a new sub-processor, or a change of an existing one, before it starts to process Customer Personal Data where reasonably possible, and you may object on reasonable data-protection grounds. If we cannot resolve your objection, you may stop using the affected part of the Service and ask for a pro-rata refund under the Refund and Cancellation Policy.`,
      ],
    },
    {
      id: 'transfers',
      title: 'Location and international transfers',
      body: [
        'Customer Personal Data is stored on your devices and, when you back up, on cloud servers that may be located in India or in other countries. We will not transfer Customer Personal Data to a country that the Government of India has restricted by notification under the DPDP Act, and we will require appropriate protection for transfers.',
      ],
    },
    {
      id: 'assistance',
      title: 'Helping you meet your obligations',
      body: [
        'Taking into account the nature of the processing, we will give you reasonable assistance, through the features of the Service and by email, so that you can:',
        {
          list: [
            'respond to requests from individuals to access, correct, erase or otherwise exercise their rights over their data;',
            'carry out data-protection assessments or consultations that the law requires; and',
            'meet your breach-notification and security obligations.',
          ],
        },
        'If we receive a request directly from an individual about Customer Personal Data, we will, unless the law prevents us, tell them to contact you and will not respond to the substance without your authorisation. We may charge a reasonable fee for assistance that goes beyond what is normal for the Service.',
      ],
    },
    {
      id: 'breach',
      title: 'Personal-data breaches',
      body: [
        'If we become aware of a personal-data breach affecting Customer Personal Data, we will notify you without undue delay and give you the information we reasonably have about its nature, the data and individuals affected, likely consequences and the measures we are taking, so that you can meet your own duties to the Data Protection Board and to affected individuals. We will take reasonable steps to contain and remediate the breach. Our notice is not an admission of fault. We keep an internal record of incidents, how we responded and what we changed, and we will cooperate reasonably with your investigation.',
      ],
    },
    {
      id: 'audits',
      title: 'Records and audits',
      body: [
        `We will make available to you information reasonably necessary to show our compliance with this DPA. Where that is not enough, you may, no more than once a year and on at least 30 days’ written notice, carry out a reasonable audit or ask us to complete a security questionnaire, during business hours, without disrupting our operations, subject to confidentiality, and at your own cost. Requests go to ${support}.`,
      ],
    },
    {
      id: 'return-deletion',
      title: 'Return and deletion',
      body: [
        'During the term you can export Customer Personal Data using the features of the Service. When your account ends, or on your written request, we will delete or anonymise Customer Personal Data within a reasonable period (we aim for 90 days), unless the law requires us to keep it. Backups are deleted in the normal cycle. Data stored on your own devices is not deleted by us, and you are responsible for removing it there.',
      ],
    },
    {
      id: 'liability',
      title: 'Liability',
      body: [
        'Each party’s liability under this DPA is subject to the limitations and exclusions in the Terms of Use. Nothing limits liability that cannot be limited under Applicable Law.',
      ],
    },
    {
      id: 'term-and-law',
      title: 'Term, changes and governing law',
      body: [
        `This DPA starts when you first use the Service and continues until all Customer Personal Data has been deleted or returned. We may update it to reflect changes in law or the Service, in the way described in the Terms. It is governed by the laws of India, and disputes are resolved under the dispute-resolution clause of the Terms of Use, with the seat in ${city}, ${state}, India.`,
        `Contact for data-protection matters: ${support}. Registered office: ${entity}, ${address}. This version (${LEGAL.version}) is effective from ${LEGAL.effective}.`,
      ],
    },
  ],
};
