import {Suspense} from 'react';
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

async function homeData(){
 const listing=catalogue().then(products=>({products,unavailable:false,issue:undefined}))
  .catch(error=>({products:[] as Product[],unavailable:true,issue:catalogueIssue(error)}));
 const published=listing.then(r=>r.products);
 const [result,branding,market,merch,t,references]=await Promise.all([
  listing,content(),marketplaceData(),merchandising(published),taxonomy(),publicReferences()
 ]);
 return {result,branding,market,merch,t,references};
}

async function Store({pending}:{pending:ReturnType<typeof homeData>}){
 const {result,branding,market,merch,t,references}=await pending;
 return <Shop taxonomy={t} content={branding} products={result.products} unavailable={result.unavailable}
  issue={result.issue} merch={merch} market={market} references={references.rows}
  referencesUnavailable={references.unavailable}/>;
}

export default async function Home(){
 if(!databaseConfigured())return <Shop content={emptyContent} products={[]} unavailable={true}/>;
 const pending=homeData();
 const [settings,branding]=await Promise.all([marketplaceData().then(m=>m.settings),content()]);
 return <>
  <Splash enabled={settings.splash&&settings.motion} logo={branding.logo_url||'/branding/pratap-mark-transparent.webp'}/>
  <Suspense fallback={<main className="pt-home-pending" aria-busy="true" aria-label="Opening shop"><div className="pt-skeleton pt-skeleton-hero"/></main>}>
   <Store pending={pending}/>
  </Suspense>
 </>;
}
