PRATAP TOOLS / RC14 STOREFRONT DEVELOPMENT

Cumulative patch based on RC13 + compilation hotfix + frontend + approved logo patch.
Stop the running Next.js process, back up changed source files, extract this ZIP into the existing project root and overwrite included files. Do not delete your project or .env.local. No database migrations, package changes, provider calls, seed data or administrator changes.

Windows CMD (existing dependencies):
  npm run typecheck
  npm run dev

Production after local verification:
  npm run build
  npm run start
Start the existing worker in a separate CMD if needed: npm run worker

New: full storefront discovery layout, five editorial departments, six profile brands, live matches, enquiry builder with user-reviewed WhatsApp message, public contact/directions/social links, new product search matching, newest sort, clear filters, detail enquiry CTA. Existing catalogue, checkout, admin and automation services preserved. Product inventory is not fabricated. Header, splash, favicon and admin use supplied logo. Editorial images are cropped from client-provided profile screenshots, not product listings. Replace with original HD photographs before launch. Contact and social URLs are from the supplied screenshots and link; verify with client before public deployment. Enquiry is a WhatsApp handoff, not a database lead or automated message. No WhatsApp Cloud API credentials required for this handoff. Existing checkout remains disabled until approved data is configured.

Verification: 157 local Node tests; TypeScript syntax transpilation; isolated Chromium markup layout checks (not a real Next.js session). Full dependency-backed compile, live browsing, provider transactions and enquiry delivery require local verification. No credentials are included.
