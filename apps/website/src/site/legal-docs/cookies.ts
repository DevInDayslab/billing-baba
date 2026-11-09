import { LEGAL, type LegalDoc } from '../legal-base';

const { entity, product, support } = LEGAL;

export const cookies: LegalDoc = {
  slug: 'cookie-policy',
  path: '/cookie-policy',
  title: 'Cookie Policy',
  short: 'How our website uses cookies and similar technologies.',
  description:
    'How billingbaba.com uses cookies, local storage and third-party content. We currently use no advertising or cross-site tracking cookies.',
  summary: [
    'Our website does not use advertising cookies or cross-site tracking.',
    'We use only what is needed to make the site work and keep it secure.',
    'Some fonts and scripts load from third-party services, which can see your IP address.',
    'You can control cookies and local storage in your browser at any time.',
  ],
  sections: [
    {
      id: 'about',
      title: 'About this policy',
      body: [
        `This Cookie Policy explains how ${entity} uses cookies and similar technologies on billingbaba.com (the "Site"). It applies to the website, not to the ${product} apps, which are covered by our Privacy Policy. Please read it with our Privacy Policy and Terms of Use.`,
      ],
    },
    {
      id: 'what-are-cookies',
      title: 'What cookies and similar technologies are',
      body: [
        'A cookie is a small text file that a website stores on your device. Similar technologies include local storage, session storage and pixels. They are used to make websites work, remember choices, keep sites secure and understand how a site is used.',
        {
          list: [
            'Session cookies last until you close your browser.',
            'Persistent cookies last for a set time or until you delete them.',
            'First-party cookies are set by the site you visit. Third-party cookies are set by another organisation, for example a provider whose content the page loads.',
          ],
        },
      ],
    },
    {
      id: 'what-we-use',
      title: 'What the Site uses today',
      body: [
        'At the time of writing, the Site does not set advertising cookies, cross-site tracking cookies or third-party analytics cookies. It uses only what is strictly necessary to deliver the pages and keep them secure.',
        {
          table: {
            head: ['Type', 'Purpose', 'Used today?'],
            rows: [
              ['Strictly necessary', 'Delivering pages, routing requests, security and abuse prevention, remembering your session choices on the Site', 'Yes, where needed. These do not need consent'],
              ['Preferences', 'Remembering settings such as a selected option', 'Only if you use a feature that stores it on your device'],
              ['Analytics and performance', 'Measuring how the Site is used', 'No'],
              ['Advertising and tracking', 'Showing ads or tracking you across sites', 'No'],
            ],
          },
        },
        'If we add optional cookies in future, we will update this policy and ask for your consent first where the law requires it, and you will be able to refuse them.',
      ],
    },
    {
      id: 'third-party',
      title: 'Third-party content and requests',
      body: [
        'To display the Site we load some resources from third-party services, including web fonts from Google Fonts and font files from the jsDelivr content-delivery network. When your browser requests these resources, the provider receives technical information such as your IP address, browser type, device information and the page you are on, under its own privacy policy. We chose these providers for performance and do not use them to track you.',
        'Our hosting provider and network infrastructure also keep technical logs of requests to deliver the Site, protect it from abuse and troubleshoot problems.',
        'The Site links to other websites and to app stores. Those sites are run by others and have their own cookie and privacy policies.',
      ],
    },
    {
      id: 'apps-and-local-storage',
      title: 'The apps and local storage',
      body: [
        `The ${product} apps store data on your device, such as your database, settings and sign-in information, so that they can work offline. This local storage is essential to how the apps work and is described in our Privacy Policy, not here.`,
      ],
    },
    {
      id: 'managing',
      title: 'How to control cookies',
      body: [
        'You can control or delete cookies and local storage through your browser settings. Each browser does this differently, so check its help pages. Blocking all cookies may stop parts of some websites from working.',
        {
          list: [
            'Delete cookies and site data from your browser’s privacy or history settings.',
            'Choose to block third-party cookies or to be asked before cookies are set.',
            'Use private or incognito windows, which discard cookies when you close them.',
            'Use browser settings or extensions that block third-party requests, such as fonts, if you prefer, although the Site may then use fallback fonts.',
          ],
        },
        'The Site does not respond to "Do Not Track" signals because it does not track you across other sites.',
      ],
    },
    {
      id: 'legal-basis',
      title: 'Legal basis',
      body: [
        'Strictly necessary cookies are used because they are needed to provide the Site you asked for. For any optional cookies we may add in future, we will rely on your consent.',
      ],
    },
    {
      id: 'changes',
      title: 'Changes to this policy',
      body: [
        `We may update this policy when our use of cookies changes or the law requires. We will post the new version here with a new date. This version (${LEGAL.version}) is effective from ${LEGAL.effective}.`,
      ],
    },
    {
      id: 'contact',
      title: 'Contact',
      body: [`Questions about cookies or this policy? Write to ${support}.`],
    },
  ],
};
