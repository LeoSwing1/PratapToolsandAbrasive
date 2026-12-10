/** @type {import('next').NextConfig} */
const config={async headers(){return process.env.PT_PRIVATE_PREVIEW==='true'||process.env.VERCEL_ENV==='preview'?[{source:'/:path*',headers:[{key:'X-Robots-Tag',value:'noindex, nofollow, noarchive'}]}]:[]},...(process.env.PT_WORKER_LOG_LEVEL==='verbose'?{}:{logging:{incomingRequests:{ignore:[/^\/api\/operations\/run(?:\?|$)/]}}}),async redirects(){return [{source:'/demo/admin/:path*',destination:'/admin',permanent:false},{source:'/demo/:path*',destination:'/',permanent:false}]}};
export default config;
