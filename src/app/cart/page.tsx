import {catalogueIssue} from '../../lib/catalogue-status';
import {marketplaceData} from '../../lib/marketplace-server';
import {taxonomy} from '../../lib/taxonomy';
import {catalogue,content} from '../../lib/storefront';import Shop,{type Product} from '../shop';
export const dynamic='force-dynamic';export const metadata={title:'Shopping cart | NEW PRATAP TOOL & ABRASIVE',robots:{index:false,follow:false}};
export default async function Cart(){const [result,branding]=await Promise.all([catalogue().then(products=>({products,unavailable:false,issue:undefined})).catch(error=>({products:[] as Product[],unavailable:true,issue:catalogueIssue(error)})),content()]);return <Shop market={await marketplaceData(false)} taxonomy={await taxonomy()} products={result.products} unavailable={result.unavailable} issue={result.issue} content={branding} listing initialCart/>}
