export type ImportProduct={sku:string;name:string;description:string;category:string;hsn:string;gst_bps:number;price_paise:number;stock:number};
export const columns=['sku','name','description','category','hsn','gst_percent','price_inr','stock'];
export function csvRows(input:string,header:readonly string[]=columns){if(input.length>300000)throw Error('CSV exceeds 300 KB');const rows:string[][]=[];let row:string[]=[],field='',quoted=false,closed=false;
 const push=()=>{row.push(field);field='';closed=false};const line=()=>{push();if(row.some(x=>x.trim()))rows.push(row);row=[]};
 input=input.replace(/^\uFEFF/,'');for(let i=0;i<input.length;i++){const c=input[i];if(quoted){if(c==='"'){if(input[i+1]==='"'){field+='"';i++}else{quoted=false;closed=true}}else field+=c;continue}if(c===','){push();continue}if(c==='\n'||c==='\r'){if(c==='\r'&&input[i+1]==='\n')i++;line();continue}if(closed)throw Error('Unexpected text after quoted field');if(c==='"'){if(field)throw Error('Invalid CSV quote');quoted=true}else field+=c}if(quoted)throw Error('Unclosed quoted field');line();
 const got=rows.shift();
 if(got?.join(',')!==header.join(',')){
  /* "CSV header must match the provided template" on its own leaves the owner guessing which of
     the admin's two importers they are on. Name the other sheet when it is recognisably that one,
     and otherwise show what was expected against what arrived. */
  const received=(got??[]).map(h=>h.trim()).join(',');
  if(/^SKU,Product name,Brand,Model/i.test(received))
   throw Error('This is the Commissioning sheet, not the catalogue template. Upload it at Products \u2192 Commissioning, which fills commercial data into products that already exist. This screen only creates new products.');
  throw Error('CSV header must match the provided template.\nExpected: '+header.join(',')+'\nReceived: '+(received||'(empty file)'));
 }if(!rows.length||rows.length>500)throw Error('Import 1–500 products at a time');return rows;}
const scaled=(s:string,max:number,label:string)=>{
 if(!/^\d{1,9}(\.\d{1,2})?$/.test(s))
  throw Error(label+' must be a plain number with up to 2 decimals, not "'+s.slice(0,20)+'" (no comma, no currency symbol)');
 const [whole,frac='']=s.split('.');const v=Number(whole)*100+Number(frac.padEnd(2,'0'));
 if(!Number.isSafeInteger(v)||v>max)throw Error(label+' is out of range');
 return v};
export function previewCatalogue(input:string,existing:string[]=[]){const raw=csvRows(input),seen=new Set<string>(),old=new Set(existing.map(s=>s.trim().toLowerCase())),rows:ImportProduct[]=[],errors:string[]=[];
 raw.forEach((r,i)=>{try{if(r.length!==columns.length)throw Error('Wrong column count: expected '+columns.length+', found '+r.length);
  const [sku,name,description,category,hsn,gst,price,stock]=r.map(x=>x.trim());
  /* One message per field. "Invalid product fields" across every row told the owner nothing about
     which column to fix, which on a 169-row sheet is the difference between a minute and an
     afternoon. The rules themselves are unchanged. */
  if(!sku)throw Error('SKU is required');
  if(sku.length>100)throw Error('SKU is longer than 100 characters');
  if(!name)throw Error('Product name is required');
  if(name.length>200)throw Error('Product name is longer than 200 characters');
  if(description.length>5000)throw Error('Description is longer than 5000 characters');
  if(!category)throw Error('Category is required');
  if(category.length>100)throw Error('Category is longer than 100 characters');
  if(!hsn)throw Error('HSN is required (4 to 8 digits, e.g. 8467 or 84672000)');
  if(!/^\d{4,8}$/.test(hsn))throw Error('HSN must be 4 to 8 digits with nothing else, not "'+hsn.slice(0,20)+'"');
  if(!gst)throw Error('GST % is required (a number such as 18)');
  if(!price)throw Error('Selling price is required (rupees, e.g. 3200.00, with no comma or currency symbol)');
  if(!stock)throw Error('Stock is required (a whole number, 0 is allowed)');
  if(!/^(0|[1-9]\d{0,5})$/.test(stock)||Number(stock)>100000)throw Error('Stock must be a whole number from 0 to 100000, not "'+stock.slice(0,20)+'"');const key=sku.toLowerCase();if(seen.has(key))throw Error('Duplicate SKU');seen.add(key);if(old.has(key))throw Error('Existing SKU: '+sku);const price_paise=scaled(price,100000000,'Selling price');if(price_paise<=0)throw Error('Selling price must be above zero');rows.push({sku,name,description,category,hsn,gst_bps:scaled(gst,10000,'GST %'),price_paise,stock:Number(stock)})}catch(e){errors.push(`Row ${i+2}: ${e instanceof Error?e.message:'Invalid row'}`)}});return {rows,errors,total:raw.length};}
export function parseCatalogue(input:string):ImportProduct[]{const p=previewCatalogue(input);if(p.errors.length)throw Error(p.errors.join('; ').slice(0,2000));return p.rows;}
