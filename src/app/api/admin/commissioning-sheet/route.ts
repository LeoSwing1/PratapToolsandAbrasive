import {sameOrigin} from '../../../../lib/commerce';
import {admin, db} from '../../../../lib/db';
import {adminActor} from '../../../../lib/finance-returns';
import {sheetCsv, readSheet} from '../../../../lib/commissioning-sheet-core';

export const dynamic = 'force-dynamic';

/* Export the drafts for the client to fill in Excel. Owner only, never cached. */
export async function GET() {
  const headers = {'Cache-Control': 'private, no-store'};
  if (!await admin()) return new Response(null, {status: 403, headers});
  try {
    const r = await db().from('products')
      .select('sku,name,category,subcategory,hsn,gst_bps,price_paise,reference_mrp_paise,stock,model_number')
      .eq('active', false).order('sku').limit(5000);
    if (r.error) return new Response(null, {status: 503, headers});
    return new Response(sheetCsv(r.data ?? []), {
      headers: {
        ...headers,
        'Content-Type': 'text/csv; charset=utf-8',
        'Content-Disposition': 'attachment; filename="commissioning-sheet.csv"',
        'X-Content-Type-Options': 'nosniff',
      },
    });
  } catch {return new Response(null, {status: 503, headers});}
}

/* Import the filled sheet. Nothing is created: a SKU that is not already a draft is reported
   back, so a typo cannot add a product. */
export async function POST(req: Request) {
  const headers = {'Cache-Control': 'private, no-store'};
  if (!await admin()) return new Response(null, {status: 403, headers});
  try {
    if(!sameOrigin(req))return new Response(null,{status:403,headers});
    const form = await req.formData();
    const file = form.get('sheet');
    if (!(file instanceof File)) return Response.json({error: 'Choose the filled sheet to upload.'}, {status: 400, headers});
    if (file.size > 4 * 1024 * 1024) return Response.json({error: 'That file is larger than 4 MiB.'}, {status: 400, headers});

    const {updates, issues, skipped} = readSheet(await file.text());
    if(issues.length)return Response.json({error:'Fix the highlighted rows and upload again. No changes were applied.',issues,skipped},{status:400,headers});
    if (!updates.length)
      return Response.json({error: 'Nothing in that sheet could be applied.', issues, skipped}, {status: 400, headers});

    const actor = await adminActor();
    const r = await db().rpc('bulk_update_product_commercials', {who: actor, rows: updates});
    if (r.error) return Response.json({error: 'Unable to import. Check the values and confirm that database migrations are up to date.', issues}, {status: 503, headers});

    return Response.json({...(r.data as object), issues, skipped}, {headers});
  } catch (error) {
    return Response.json({error: 'The sheet could not be read. Check CSV formatting and retry.'}, {status: 400, headers});
  }
}
