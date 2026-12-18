export default function BrandLoader({label='Loading'}:{label?:string}){
 return <div className="pt-brandload" role="status" aria-label={label}>
  <img src="/branding/pratap-mark-transparent.webp" width="36" height="36" alt=""/>
 </div>;
}
