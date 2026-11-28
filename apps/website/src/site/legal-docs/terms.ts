import { LEGAL, type LegalDoc } from '../legal-base';

const { entity, product, support, address, city, state } = LEGAL;

export const terms: LegalDoc = {
  slug: 'terms',
  path: '/terms',
  title: 'Terms of Use',
  short: 'The agreement that governs your use of Billing Baba.',
  description:
    'The terms governing your use of Billing Baba: accounts, plans and payment, your data, compliance duties, acceptable use, liability, arbitration and governing law.',
  summary: [
    'You own your business data. We use it only to run Billing Baba for you.',
    'You are responsible for the accuracy and legality of the invoices, tax details and records you create. Billing Baba does not file returns or give tax advice.',
    'Plans run for a fixed period you choose. Refunds are covered by our Refund and Cancellation Policy.',
    'We work hard to keep the Service reliable and the app is built to work offline, but we cannot promise it will never fail.',
    'Our liability is limited, and disputes are resolved by arbitration under Indian law.',
  ],
  sections: [
    {
      id: 'about-these-terms',
      title: 'About these Terms',
      body: [
        `These Terms of Use (the "Terms") are a legally binding agreement between you and ${entity}, a company incorporated in India with its registered office at ${address} ("we", "us" or "our"), the operator of ${product}. They govern your access to and use of the ${product} website at billingbaba.com, the ${product} applications for Windows, macOS, Android and iOS, our cloud backup and synchronisation services, and any related software, documentation, updates and support (together, the "Service").`,
        'Please read these Terms carefully. They contain important provisions about your responsibilities, limits on our liability, and how disputes are resolved.',
      ],
    },
    {
      id: 'definitions',
      title: 'Key definitions',
      body: [
        {
          list: [
            '"You" or "Customer" means the individual or the business entity that registers for, accesses or uses the Service. If you accept these Terms for a business, "you" includes that business.',
            '"Authorised User" means a person you invite or allow to use the Service under your account, such as an employee, cashier or accountant.',
            '"Your Data" means all data, records and content that you or your Authorised Users create, upload or store in the Service, including items, parties, invoices, purchases, payments, expenses, reports, images and attachments.',
            '"Customer Personal Data" means personal data about your own customers, suppliers, staff or other individuals that is contained in Your Data.',
            '"Plan" means a paid subscription to the Service for a fixed period, as shown on our pricing page or at checkout.',
            '"Beta Feature" means any feature we describe as beta, early access, preview, experimental or "coming soon".',
            '"Applicable Law" means all laws, rules, regulations and orders of India that apply to you, to us or to the Service, including the Information Technology Act, 2000, the Digital Personal Data Protection Act, 2023, the Consumer Protection Act, 2019 and the goods and services tax and income tax laws.',
          ],
        },
      ],
    },
    {
      id: 'acceptance',
      title: 'Acceptance and electronic contract',
      body: [
        'By creating an account, clicking to accept, installing the software or otherwise accessing or using the Service, you agree to be bound by these Terms and by the documents they refer to: our Privacy Policy, Refund and Cancellation Policy, Cookie Policy, Acceptable Use Policy and, where it applies, our Data Processing Addendum (together, the "Policies"). If you do not agree, you must not use the Service.',
        'These Terms are an electronic record under the Information Technology Act, 2000 and the rules made under it. They do not require any physical or digital signature. Your acceptance by electronic means is a valid and binding acceptance.',
        'If you use the Service on behalf of a business, you represent and warrant that you have authority to bind that business to these Terms.',
      ],
    },
    {
      id: 'changes-to-terms',
      title: 'Changes to these Terms',
      body: [
        `We may update these Terms or the Policies from time to time, for example to reflect changes in the Service, our business or the law. We will post the updated version with a new effective date and, for material changes, give you reasonable notice in the Service or by email. Changes take effect on the date stated. If you continue to use the Service after that date, you accept the updated Terms. If you do not agree to a change, you must stop using the Service and may request a refund only as described in the Refund and Cancellation Policy.`,
        `These Terms (version ${LEGAL.version}) are effective from ${LEGAL.effective}.`,
      ],
    },
    {
      id: 'the-service',
      title: 'The Service',
      body: [
        `${product} is offline-first billing, point-of-sale and inventory software for businesses in India. It stores Your Data on your own device first and, when you are online, backs it up to the cloud and synchronises it across your devices.`,
        'We may add, change, suspend or discontinue features, platforms or integrations from time to time. Where a change materially reduces the core functionality of a paid Plan, we will give reasonable notice and handle any refund under the Refund and Cancellation Policy.',
        'Information on our website about features that are not yet released is for general information only. We do not promise when, or whether, any such feature will be released.',
      ],
    },
    {
      id: 'eligibility',
      title: 'Eligibility',
      body: [
        'The Service is intended for businesses and professionals. To use it you must be at least 18 years old, capable of entering into a binding contract under the Indian Contract Act, 1872, and not barred from using the Service under Applicable Law.',
        'You must use the Service for lawful business purposes. You are responsible for ensuring that your use of the Service complies with the laws that apply to your business.',
      ],
    },
    {
      id: 'accounts',
      title: 'Accounts and security',
      body: [
        'To use most of the Service you must create an account. You agree to give accurate, current and complete information and to keep it up to date. You may sign in using methods we offer, such as a mobile number with a one-time password.',
        'You are responsible for all activity under your account, including activity by Authorised Users. Keep your login details, one-time passwords and devices secure, and do not share them. Tell us immediately at ' +
          support +
          ' if you suspect unauthorised access or a security breach.',
        'You decide who your Authorised Users are and what access they have. You are responsible for removing access when someone leaves your business, and for ensuring Authorised Users comply with these Terms.',
        'We may refuse registration, or suspend or close an account, if we reasonably believe the information provided is false, the account is used for unlawful activity, or it was created to circumvent a suspension or these Terms.',
      ],
    },
    {
      id: 'plans-and-payment',
      title: 'Plans, fees and payment',
      body: [
        'The Service is offered under paid Plans for a fixed period (for example 1, 3, 6 or 12 months). The price, discount, duration and any limits are shown on our pricing page and at checkout before you pay. By purchasing a Plan you authorise us, and our payment providers, to charge the price shown.',
        'All prices are in Indian rupees. Goods and services tax and other applicable taxes are payable by you in addition where required by law and will be shown at checkout or on your invoice. If you are required by law to deduct tax at source, you must tell us in advance and pay us the amount so that we receive the full price net of that deduction.',
        'Payments are processed by third-party payment providers and are subject to their terms. We do not store your full card number, UPI PIN or net-banking credentials. A payment is complete only when we receive confirmation from the payment provider.',
        'Unless we clearly tell you otherwise at checkout, a Plan does not renew automatically and ends on its end date. If we ever offer automatic renewal, we will disclose it clearly before you pay, obtain your consent, and comply with the rules of the Reserve Bank of India on recurring payments, and you will be able to cancel it.',
        'We may change our prices, Plans or discounts. A change applies only to purchases made after it takes effect and does not change a Plan you have already paid for. Promotional prices are limited to the stated period and conditions.',
        'We will issue you an invoice for your purchase. You are responsible for providing accurate billing details, including any GSTIN, at the time of purchase, as changes to invoices after issue may not be possible.',
        'If a payment fails, is reversed or charged back, we may suspend or limit your access until the amount is paid. We may also recover reasonable costs of collection to the extent permitted by law.',
        'Cancellations and refunds are governed by our Refund and Cancellation Policy.',
      ],
    },
    {
      id: 'licence',
      title: 'Licence to use the Service',
      body: [
        `Subject to these Terms and payment of the fees for your Plan, we grant you a limited, non-exclusive, non-transferable, non-sublicensable, revocable licence during the term of your Plan to install and use the ${product} applications on devices you own or control, and to access the Service, for your own internal business purposes.`,
        'You must not, and must not allow anyone else to:',
        {
          list: [
            'copy, modify, adapt, translate or create derivative works of the Service or any part of it;',
            'sell, resell, rent, lease, lend, sublicense, host for others, or otherwise make the Service available to third parties, except to your Authorised Users;',
            'reverse engineer, decompile, disassemble or try to discover the source code, algorithms or data structures of the Service, except to the extent applicable law expressly permits despite this restriction;',
            'remove, obscure or alter any proprietary notice, label or mark;',
            'circumvent or disable any security, licensing, usage or access control;',
            'use the Service to build or train a competing product, or to benchmark it for publication without our written consent; or',
            'access the Service by automated means, such as scraping or bots, other than interfaces we provide for that purpose.',
          ],
        },
        'The Service is licensed, not sold. We and our licensors keep all rights not expressly granted to you.',
      ],
    },
    {
      id: 'third-party-software',
      title: 'Third-party and open-source software',
      body: [
        'The Service includes software and components supplied by third parties, including open-source software. Those components are licensed under their own terms, which apply to them instead of these Terms to the extent they conflict. Nothing in these Terms limits your rights under an open-source licence.',
      ],
    },
    {
      id: 'your-data',
      title: 'Your Data',
      body: [
        'As between you and us, you own Your Data. We do not claim ownership of it. You are solely responsible for Your Data, including its accuracy, quality, legality and the right to store and use it.',
        'You grant us a worldwide, non-exclusive, royalty-free licence, during the term of your use of the Service and for the retention periods described in our Privacy Policy, to host, store, copy, process, transmit, back up and display Your Data only as needed to provide, secure, maintain and support the Service for you, to prevent or address technical or security issues, to comply with Applicable Law, and as you instruct.',
        'We may create aggregated and de-identified data that does not identify you or any individual, and use it to operate, secure and improve the Service and to produce statistics.',
        'Because the Service stores data on your devices first, you are responsible for the security, maintenance and backup of your devices and for keeping your own copies of important records. You can export Your Data from within the Service where the export feature is available.',
        'How we handle personal data is described in our Privacy Policy. Where we process Customer Personal Data on your behalf, our Data Processing Addendum applies.',
      ],
    },
    {
      id: 'customer-personal-data',
      title: 'Personal data of your customers',
      body: [
        'If Your Data includes personal data about your customers, suppliers, staff or others, you confirm that you have a lawful basis to collect, hold and use it for the purposes for which you use the Service, that you have given any notices and obtained any consents the law requires, and that your instructions to us comply with Applicable Law.',
        'You are responsible for responding to requests from the individuals concerned. Where we process such data on your behalf we will act on your documented instructions as described in the Data Processing Addendum.',
      ],
    },
    {
      id: 'compliance',
      title: 'Tax, accounting and legal compliance is your responsibility',
      body: [
        `${product} helps you create invoices, bills, estimates, delivery challans, credit notes and reports, including GST-related documents. You alone are responsible for the accuracy, completeness and legality of every document you create or issue, the tax rates, HSN or SAC codes and place-of-supply rules you apply, the returns and statements you file, and your compliance with the goods and services tax, income tax, companies, consumer-protection, weights-and-measures, labour and other laws that apply to your business.`,
        'Unless we expressly state in writing that a specific feature does so, the Service does not file returns or statements with any authority, does not generate government-registered documents (such as e-invoice reference numbers or e-way bills), and does not guarantee that any document or report meets a particular legal or reporting requirement.',
        'You are responsible for keeping the books, records and invoices that the law requires you to keep, for the period the law requires, and in the form the law requires. The Service is a tool to help you do this, not a substitute for your obligations.',
        'We do not provide legal, tax, accounting or financial advice. Reports, calculations, summaries and suggestions are provided for convenience and must be reviewed by you or a qualified professional before you rely on them or submit them to any authority.',
      ],
    },
    {
      id: 'offline-and-sync',
      title: 'Offline use, synchronisation and backup',
      body: [
        'The Service is designed to keep working without an internet connection. Changes made offline are stored on your device and synchronised when you are next online.',
        'Synchronisation depends on your connection, your devices and the version of the software you run. We work to make it reliable, but we do not guarantee that every change will synchronise immediately, that conflicting changes made on different devices will always resolve as you expect, or that data will never be lost, corrupted or duplicated.',
        'Use of the Service on a device that is lost, shared, rooted or jailbroken, or that is running an unsupported system, is at your own risk. To reduce risk you should keep the app up to date, keep your devices secure and in good working order, sign in and sync regularly, and export or copy important records.',
        'Cloud backups are provided as a convenience. We do not guarantee that a backup will be available or complete at any given time, and you should not treat the cloud copy as your only copy.',
      ],
    },
    {
      id: 'third-party-services',
      title: 'Third-party services and app stores',
      body: [
        'The Service may work with or depend on third-party services, such as payment providers, cloud infrastructure, AI processing, messaging channels like WhatsApp and SMS, email delivery, printers, barcode scanners and other hardware you connect, app stores and device operating systems. Those services are provided by others under their own terms and privacy policies. We do not control them and are not responsible for their availability, content, security or conduct.',
        'If you use messaging features to contact your customers, you are solely responsible for having the right to contact them, for the content of the messages, and for complying with the terms of the messaging provider and Applicable Law, including telecom and anti-spam regulations.',
        'If you download the Service from an app store, you also agree to that store’s terms. The store provider is not a party to these Terms, has no obligation to provide support or maintenance, and is not responsible for any claim relating to the Service.',
      ],
    },
    {
      id: 'beta-and-automated-features',
      title: 'AI-assisted features and Beta Features',
      body: [
        `${product} includes AI-assisted features, such as reading an uploaded purchase bill or supplier invoice to fill in a purchase entry, and suggesting product details from a barcode number. These features send the file or number you provide to a third-party AI service (currently Google Gemini) to produce the result, as explained in our Privacy Policy.`,
        'Results from AI-assisted features are suggestions only. They can be incomplete, wrong or out of date, for example a misread amount, tax rate, HSN code, GSTIN or date. You must check every field and correct it before you save, send or rely on the entry. You remain fully responsible for any record you confirm, for the accuracy of your books and tax filings, and for the right to upload the documents you upload. We do not promise any level of accuracy and do not give accounting, tax or legal advice.',
        'We may also offer Beta Features, including features announced as "coming soon". Beta Features are provided "as is", may be incomplete, may change or be withdrawn at any time, are excluded from any availability commitment, and may produce results that are inaccurate or unsuitable. Features marked "coming soon" on our website, such as an assistant that works through WhatsApp, are not part of the Service until they are released, and we will update these Terms and the Privacy Policy before they launch.',
        'We may use feedback about these features to improve them, in line with our Privacy Policy. We do not use the documents you upload to train AI models.',
      ],
    },
    {
      id: 'acceptable-use',
      title: 'Acceptable use',
      body: [
        'You must use the Service lawfully and in accordance with our Acceptable Use Policy, which forms part of these Terms. In particular, you must not use the Service to create false or misleading invoices or records, to evade tax, to send unlawful or unsolicited messages, to infringe anyone’s rights, or to harm, overload, probe or gain unauthorised access to the Service or to other users or systems.',
      ],
    },
    {
      id: 'security-and-reporting',
      title: 'Security and responsible disclosure',
      body: [
        'We use reasonable technical and organisational measures to protect the Service. You are responsible for the security of your own devices, networks and credentials.',
        `If you find a security vulnerability, please report it to ${support} and give us reasonable time to fix it before you disclose it. Do not access or modify data that is not yours, disrupt the Service, or test with real customer data.`,
      ],
    },
    {
      id: 'availability-and-support',
      title: 'Availability, maintenance and support',
      body: [
        'We aim to keep the Service available but do not promise that it will be uninterrupted, timely, secure or error-free. We may carry out scheduled or emergency maintenance, and parts of the Service depend on third parties and your own devices and connectivity.',
        `Support is provided by email at ${support} during our normal business hours. We aim to respond promptly but do not commit to specific response or resolution times unless your Plan states them in writing.`,
        'We may release updates, including updates required for security or compatibility. You are responsible for installing updates, and older versions may stop working or lose support.',
      ],
    },
    {
      id: 'intellectual-property',
      title: 'Intellectual property',
      body: [
        `The Service, including its software, source and object code, design, user interface, text, graphics, logos, documentation and the ${product} name, logo and marks, is owned by ${entity} or its licensors and is protected by copyright, trademark and other intellectual-property laws. Except for the limited licence in these Terms, no rights are granted to you, and you may not use our names, logos or marks without our prior written permission.`,
        'If you give us feedback, ideas or suggestions about the Service, you grant us a perpetual, irrevocable, worldwide, royalty-free licence to use them for any purpose without obligation to you.',
        `If you believe content in the Service infringes your intellectual-property rights, send a notice with enough detail to identify the content and your rights to ${support}.`,
      ],
    },
    {
      id: 'confidentiality',
      title: 'Confidentiality',
      body: [
        'Each of us may receive non-public information from the other that is marked confidential or that a reasonable person would understand to be confidential. The receiving party will use it only to perform or exercise rights under these Terms, protect it with reasonable care, and not disclose it except to people who need to know it and are bound by confidentiality, or as required by law. This does not apply to information that is public through no fault of the receiving party, was already known to it, is independently developed, or is lawfully received from another source.',
      ],
    },
    {
      id: 'suspension',
      title: 'Suspension',
      body: [
        'We may suspend or restrict your access to all or part of the Service, immediately and without liability, if we reasonably believe that you have breached these Terms or the Acceptable Use Policy, that a payment is overdue or has been reversed, that your use poses a risk to the security, integrity or performance of the Service or to other users, that continued access would be unlawful, or if a court or authority requires it.',
        'Where reasonable and lawful, we will notify you and give you a chance to remedy the problem. A suspension does not entitle you to a refund and does not extend the end date of your Plan.',
      ],
    },
    {
      id: 'termination',
      title: 'Termination and its effects',
      body: [
        'You may stop using the Service at any time. Your rights to any refund are set out in the Refund and Cancellation Policy.',
        'We may terminate your account and these Terms with notice if you materially breach them and do not fix the breach within a reasonable period after we ask, immediately if the breach is incapable of remedy or involves unlawful activity or risk to others, or if we stop offering the Service (in which case we will give reasonable notice and a pro-rata refund for any unused paid period).',
        'On termination your licence ends and you must stop using the Service. We will retain and delete Your Data as described in the Privacy Policy. You should export Your Data before your account ends, because after the deletion period we may be unable to recover it.',
        'Provisions that by their nature should survive termination will survive, including those on payment, Your Data, compliance, intellectual property, confidentiality, disclaimers, limitation of liability, indemnity, governing law and dispute resolution.',
      ],
    },
    {
      id: 'disclaimers',
      title: 'Disclaimers',
      body: [
        'TO THE FULLEST EXTENT PERMITTED BY LAW, THE SERVICE AND EVERYTHING PROVIDED THROUGH IT ARE PROVIDED "AS IS" AND "AS AVAILABLE", WITHOUT WARRANTIES OF ANY KIND, WHETHER EXPRESS, IMPLIED OR STATUTORY, INCLUDING ANY WARRANTY OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE, TITLE, NON-INFRINGEMENT, ACCURACY, COMPLETENESS OR QUIET ENJOYMENT.',
        'WE DO NOT WARRANT THAT THE SERVICE WILL MEET YOUR REQUIREMENTS, BE UNINTERRUPTED, SECURE OR ERROR-FREE, THAT DEFECTS WILL BE CORRECTED, THAT DATA WILL NOT BE LOST OR CORRUPTED, THAT SYNCHRONISATION OR BACKUP WILL ALWAYS SUCCEED, OR THAT ANY REPORT, CALCULATION OR DOCUMENT IS CORRECT OR COMPLIES WITH ANY LAW.',
        'Nothing in these Terms excludes or limits any right you have under the Consumer Protection Act, 2019 or any other law that cannot lawfully be excluded or limited.',
      ],
    },
    {
      id: 'limitation-of-liability',
      title: 'Limitation of liability',
      body: [
        'TO THE FULLEST EXTENT PERMITTED BY LAW, NEITHER WE NOR OUR DIRECTORS, EMPLOYEES, AFFILIATES, LICENSORS OR SERVICE PROVIDERS WILL BE LIABLE FOR ANY INDIRECT, INCIDENTAL, SPECIAL, CONSEQUENTIAL, EXEMPLARY OR PUNITIVE DAMAGES, OR FOR ANY LOSS OF PROFIT, REVENUE, BUSINESS, GOODWILL, ANTICIPATED SAVINGS OR DATA, ARISING OUT OF OR IN CONNECTION WITH THE SERVICE OR THESE TERMS, EVEN IF WE HAVE BEEN ADVISED OF THE POSSIBILITY OF SUCH LOSS, AND WHETHER IN CONTRACT, TORT (INCLUDING NEGLIGENCE), BREACH OF STATUTORY DUTY OR OTHERWISE.',
        'OUR TOTAL AGGREGATE LIABILITY ARISING OUT OF OR IN CONNECTION WITH THE SERVICE OR THESE TERMS WILL NOT EXCEED THE AMOUNT YOU ACTUALLY PAID TO US FOR THE SERVICE IN THE THREE (3) MONTHS BEFORE THE EVENT THAT FIRST GAVE RISE TO THE CLAIM.',
        'We are not liable for any loss caused by events or services outside our reasonable control, including your devices, networks or connectivity, third-party services, your own acts or omissions, or inaccuracies in Your Data.',
        'Nothing in these Terms excludes or limits liability for fraud, wilful misconduct or gross negligence, for death or personal injury caused by negligence, or for anything else that cannot be excluded or limited under Applicable Law, including any rights you have as a consumer under the Consumer Protection Act, 2019. The limits above apply to the fullest extent permitted by law.',
        'You are responsible for keeping your own records and for checking that your invoices, GST returns, e-invoices and e-way bills are correct and filed on time. The Service helps you prepare them but does not file returns or guarantee that a document is accepted by a tax portal, and we are not liable for penalties, interest or notices that arise from the information you enter, the output you confirm, or changes in tax rules.',
      ],
    },
    {
      id: 'indemnity',
      title: 'Indemnity',
      body: [
        'You agree to defend, indemnify and hold harmless us and our directors, officers, employees, affiliates and service providers from and against all claims, demands, losses, liabilities, penalties, damages and expenses (including reasonable legal fees) arising out of or relating to: (a) Your Data, including any claim that it is unlawful or infringes anyone’s rights; (b) documents you issue to your customers and any tax return, statement or filing you make; (c) your breach of these Terms, the Policies or Applicable Law; (d) your messages to third parties; or (e) the acts or omissions of your Authorised Users.',
        'We will tell you promptly about a claim you must indemnify, and you will have sole control of its defence and settlement, provided you do not settle in a way that imposes an obligation on us without our consent.',
      ],
    },
    {
      id: 'force-majeure',
      title: 'Events beyond our control',
      body: [
        'We are not in breach of these Terms and are not liable for any failure or delay in performing them caused by events beyond our reasonable control, including natural disasters, epidemics, war, terrorism, civil unrest, strikes, government action or restriction, power failures, failures of telecommunications or internet networks, or failures of third-party infrastructure or services.',
      ],
    },
    {
      id: 'governing-law',
      title: 'Governing law',
      body: ['These Terms and any dispute arising out of or in connection with them or the Service are governed by the laws of India, without regard to conflict-of-laws principles.'],
    },
    {
      id: 'disputes',
      title: 'Dispute resolution and arbitration',
      body: [
        `Informal resolution. Before starting any formal proceeding, you and we will try in good faith to resolve a dispute informally. Please write to ${support} with a description of the dispute and what you are seeking. If it is not resolved within thirty (30) days, either of us may proceed as set out below.`,
        `Arbitration. Any dispute, claim or controversy arising out of or relating to these Terms or the Service, including its existence, validity, interpretation, breach or termination, that is not resolved informally will be finally resolved by arbitration under the Arbitration and Conciliation Act, 1996, as amended. The tribunal will consist of a sole arbitrator appointed by agreement or, failing agreement within thirty (30) days, appointed in accordance with that Act. The seat and venue of arbitration will be ${city}, ${state}, India. The language of the proceedings will be English. The award will be final and binding and may be enforced in any court of competent jurisdiction.`,
        `Courts. Subject to the arbitration agreement, and for interim relief, enforcement and any matter that cannot be arbitrated, the courts at ${city}, ${state}, India have exclusive jurisdiction. Nothing in this clause limits any non-waivable right you have under consumer-protection law, including to approach a consumer commission with jurisdiction.`,
        'To the extent the law allows, claims must be brought in your individual capacity and not as a plaintiff or class member in a class, collective or representative proceeding.',
      ],
    },
    {
      id: 'notices',
      title: 'Notices and electronic communications',
      body: [
        'You agree that we may give you notices and other communications electronically, by posting them in the Service or on our website, or by sending them to the email address or mobile number linked to your account. A notice is treated as received when we send or post it. You are responsible for keeping your contact details current.',
        `Notices to us must be sent to ${support}, with a copy by post to our registered office: ${entity}, ${address}.`,
      ],
    },
    {
      id: 'assignment',
      title: 'Assignment and subcontracting',
      body: [
        'You may not assign or transfer your rights or obligations under these Terms without our prior written consent. We may assign or transfer these Terms, in whole or in part, to an affiliate or to a successor in a merger, acquisition, reorganisation or sale of assets, and may use subcontractors and service providers to perform our obligations.',
      ],
    },
    {
      id: 'general',
      title: 'General',
      body: [
        {
          list: [
            'Entire agreement: these Terms and the Policies are the entire agreement between you and us about the Service and replace any earlier understanding about it.',
            'Severability: if any provision is held invalid or unenforceable, it will be limited to the minimum extent necessary and the rest will remain in effect.',
            'No waiver: our failure to enforce a right or provision is not a waiver of it.',
            'Relationship: you and we are independent contracting parties. Nothing creates a partnership, joint venture, agency or employment relationship.',
            'No third-party rights: except for our affiliates and licensors, no one other than you and us has any right to enforce these Terms.',
            'Interpretation: headings are for convenience only. "Including" means "including without limitation".',
            'Language: these Terms are made in English. Any translation is for convenience, and the English version prevails.',
          ],
        },
      ],
    },
    {
      id: 'contact',
      title: 'Contact us',
      body: [
        `Questions about these Terms? Write to ${support}. ${product} is operated by ${entity}, registered office: ${address}. For complaints and privacy requests, see our Grievance Redressal page and Privacy Policy.`,
      ],
    },
  ],
};
