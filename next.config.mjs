/** @type {import('next').NextConfig} */
const config={...(process.env.PT_WORKER_LOG_LEVEL==='verbose'?{}:{logging:{incomingRequests:{ignore:[/^\/api\/operations\/run(?:\?|$)/]}}}),async redirects(){return [{source:'/demo/admin/:path*',destination:'/admin',permanent:false},{source:'/demo/:path*',destination:'/',permanent:false}]}};
export default config;
