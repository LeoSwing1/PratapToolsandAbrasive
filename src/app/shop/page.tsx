import {publicReferences} from '../../lib/public-references';
import {catalogueIssue} from '../../lib/catalogue-status';
import {marketplaceData} from '../../lib/marketplace-server';
import {taxonomy} from '../../lib/taxonomy';
import {catalogue,content} from '../../lib/storefront';import Shop,{type Product} from '../shop';
export const dynamic='force-dynamic';export const metadata={title:'Shop tools & abrasives | NEW PRATAP TOOL & ABRASIVE'};
export default async function CataloguePage({searchParams}:{searchParams:Promise<{q?:string;category?:string}>}){const params=await searchParams;const [result,branding]=await Promise.all([catalogue().then(products=>({products,unavailable:false,issue:undefined})).catch(error=>({products:[] as Product[],unavailable:true,issue:catalogueIssue(error)})),content()]);const q=typeof params.q==='string'?params.q.slice(0,120):'',category=typeof params.category==='string'?params.category.slice(0,120):'';const references=await publicReferences();return <Shop references={references.rows} referencesUnavailable={references.unavailable} market={await marketplaceData(false)} taxonomy={await taxonomy()} key={q+'|'+category} products={result.products} unavailable={result.unavailable} issue={result.issue} content={branding} listing initialQuery={q} initialCategory={category}/>}
