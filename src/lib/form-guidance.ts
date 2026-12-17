/** Serializable, intentionally safe validation responses shared by client and server. */
export type Guidance = {message:string;target:string};
export type GuidanceState = Guidance | null;
export const guide=(target:string,message:string):Guidance=>({target,message});
export function selectionIssue(count:number):GuidanceState{
 return count===0?guide('selection','Select at least one model in the catalogue before continuing.'):count>500?guide('selection','Select no more than 500 models at a time.'):null;
}
export function referenceVisibilityIssue(ids:string[],mode:string,confirmation:string):GuidanceState{
 const selected=selectionIssue(ids.length);if(selected)return selected;
 if(ids.some(id=>!/^([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/i.test(id)))return guide('selection','The selection is no longer valid. Refresh the list and select the models again.');
 if(mode!=='publish'&&mode!=='hide')return guide('form','Choose whether to publish or hide the selected references.');
 if(mode==='publish'&&confirmation!=='yes')return guide('confirm','Review the selected model identities and display permissions, then tick the confirmation checkbox before publishing.');
 return null;
}
/** First invalid commercial field; never supplies or changes owner-provided values. */
export function draftFieldIssue(f:Record<string,string>):GuidanceState{
 for(const [key,label] of [['brand','confirmed brand'],['model','exact model'],['sku','SKU'],['name','product name'],['category','category']] as const){
  if(!f[key]?.trim())return guide(key,'Enter the '+label+'.');
 }
 if(/^UNCONFIRMED/i.test(f.brand.trim()))return guide('brand','Confirm the real manufacturer before creating a product.');
 if(!f.brand_id)return guide('brand_id','Select the approved brand record.');
 if(!f.category_id)return guide('category_id','Select the approved category record.');
 if(f.sku.trim().length>100)return guide('sku','Use a SKU of 100 characters or fewer.');
 if((f.brand.trim()+' '+f.model.trim()+' — '+f.name.trim()).length>200)return guide('name','Shorten the product name so the full name including brand and model is at most 200 characters.');
 if(f.category.trim().length>100)return guide('category','Use a category name of 100 characters or fewer.');
 if((f.description??'').trim().length>5000)return guide('description','Keep the description to 5,000 characters or fewer.');
 if(!/^\d{1,9}(\.\d{1,2})?$/.test((f.price??'').trim())||Number(f.price)<=0||Number(f.price)>1000000)return guide('price','Enter the approved positive selling price in INR, with at most two decimal places.');
 if(!/^\d{1,9}(\.\d{1,2})?$/.test((f.gst??'').trim())||Number(f.gst)>100)return guide('gst','Enter the confirmed GST percentage between 0 and 100, with at most two decimal places.');
 if(!/^\d{4,8}$/.test((f.hsn??'').trim()))return guide('hsn','Enter the confirmed 4–8 digit HSN code.');
 if(!/^(0|[1-9]\d{0,5})$/.test((f.stock??'').trim())||Number(f.stock)>100000)return guide('stock','Enter the counted opening stock as a whole number from 0 to 100,000.');
 if(f.confirm!=='yes')return guide('confirm','Review the exact product, tax, price and counted stock, then tick the owner confirmation checkbox.');
 return null;
}
