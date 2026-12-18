# Master 38 · Windows CMD upgrade

Start from the existing project. Stop the local server with Ctrl+C. Back up the project, including local changes, and take a database backup before upgrading. Keep .env.local, your lockfile and Git branch in place. The ZIP has no parent folder. Adjust the download path if needed.

If the photo register has local edits, preserve them before extracting. Merge your permissions and local photo paths from the backup by candidate_key, verifying the specific image before carrying approval forward. Keep private-catalogue and private-merchant off public hosting.

~~~cmd
cd /d C:\CURRENT-PROJECTS\pratap-ecom
git status --short
tar -xf "%USERPROFILE%\Downloads\Pratap-Tools-Master-38.zip"
npm install
npm run clean:obsolete
node scripts\sync-migration-manifest.mjs --check
npm run catalogue:photo-audit
npm test
npm run typecheck
npm run verify:pdf
npm run build
~~~

Use the project's supported Node version. Verification here used Node 24. Stop at any failed command. Cleanup removes retired demo and preview paths and known superseded provider routes. If cleanup flags a modified provider file, preserve it outside the project and reconcile it before retrying.

## Database and startup

Verify the database target privately and test on staging first. With migrations 001–064 recorded, only 065 is new. Inspect unexpected pending versions before applying them. Never run FRESH_INSTALL.sql against an existing shop. Keep payment activation off pending merchant verification and separate end-to-end checks.

~~~cmd
npm run db:migrate
npm run preflight
npm start
~~~

Review preflight warnings and open http://localhost:3000/admin/catalogue. Check the owner, shipping, billing, stock and checkout settings before selling. Use the existing deployment branch when ready, review git status, and keep all private inputs and environment files out of Git. This release does not push or deploy anything.

## First products

1. Under Products → Commissioning choose the first few models and create drafts. Select all models is available for a complete import. This step creates no stock.
2. Link the drafts in groups by the correct active shop category. Confirm the brand and exact model. Review any unresolved links in Brands & categories.
3. In private-catalogue/Pratap-Client-Pricing-169.csv keep SKUs unchanged. Fill HSN, GST %, MRP and selling price in rupees for your chosen SKUs. Keep HSN as text in Excel. Save as CSV UTF-8 and import in Commissioning. Blank values leave existing values alone. Check the result for rejected rows and unmatched SKUs. Counts, notes and warranty columns are for review only.
4. In Purchases record the supplier invoice, actual quantities, costs and lot warranty. Review before approving. Avoid receiving the same invoice twice. Confirm real stock, GST and HSN.
5. Under Reference catalogue & images review exact SKU photos and permission to publish. Attach the approved image to the matching product and verify its gallery. Missing-Photos-61.csv lists models without a local candidate at release time.
6. Review the publish step for each draft, approve only complete products and inspect the category and product pages. Test guest cart, shipping and checkout on staging. Selling still depends on real serviceable zones, billing approval, fulfilment and checkout configuration.
