import {publicReferences} from '../lib/public-references';
import {catalogueIssue} from '../lib/catalogue-status';
import {marketplaceData} from '../lib/marketplace-server';
import {taxonomy} from '../lib/taxonomy';
import {databaseConfigured} from '../lib/db';
import {content,catalogue,emptyContent} from '../lib/storefront';
import {merchandising} from '../lib/merchandising';
import Splash from './splash';
import Shop, {type Product} from './shop';
export const dynamic='force-dynamic';
export default async function Home(){if(!databaseConfigured())return <Shop content={emptyContent} products={[]} unavailable={true}/>;const [result,branding]=await Promise.all([catalogue().then(products=>({products,unavailable:false,issue:undefined})).catch(error=>({products:[] as Product[],unavailable:true,issue:catalogueIssue(error)})),content()]);const {products,unavailable}=result;const [merch,market,references]=await Promise.all([merchandising(products),marketplaceData(),publicReferences()]);return <><Splash enabled={market.settings.splash&&market.settings.motion} logo={branding.logo_url||"/branding/pratap-logo.jpg"}/><Shop taxonomy={await taxonomy()} content={branding} products={products} unavailable={unavailable} issue={result.issue} merch={merch} market={market} references={references.rows} referencesUnavailable={references.unavailable}/></>}
