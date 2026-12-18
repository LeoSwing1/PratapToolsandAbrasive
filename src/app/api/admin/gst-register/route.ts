import {invoiceRegister} from '../../../../lib/invoice-register';
import {admin} from '../../../../lib/db';
import {buildRegister, registerCsv} from '../../../../lib/gst-register-core';

export const dynamic = 'force-dynamic';

/* GST register export for filing. Owner only, never cached, and built from the same immutable
   snapshots the invoices themselves were rendered from. */
export async function GET(req: Request) {
  const headers = {'Cache-Control': 'private, no-store'};
  if (!await admin()) return new Response(null, {status: 403, headers});
  try {
    const url = new URL(req.url);
    const period = url.searchParams.get('period') ?? undefined;
    const fy = url.searchParams.get('fy') ?? undefined;
    // Reject anything that is not a period or financial year rather than filtering on free text.
    if (period && !/^\d{4}-\d{2}$/.test(period)) return new Response(null, {status: 400, headers});
    if (fy && !/^\d{4}-\d{2}$/.test(fy)) return new Response(null, {status: 400, headers});

    const data=buildRegister(await invoiceRegister(),{period, financialYear:fy});
    if(data.unreadable.length)return new Response('Some invoice snapshots could not be read. Review GST bills before exporting.',{status:409,headers});
    const csv=registerCsv(data);
    const suffix = period || fy || 'all';
    return new Response(csv, {
      headers: {
        ...headers,
        'Content-Type': 'text/csv; charset=utf-8',
        'Content-Disposition': `attachment; filename="gst-register-${suffix}.csv"`,
        'X-Content-Type-Options': 'nosniff',
      },
    });
  } catch {
    return new Response(null, {status: 503, headers});
  }
}
