# Pratap Tools — Creative asset workflow

Use only approved logo files and real product photographs for product listings. General editorial industrial artwork must not be passed off as a specific stocked product. Campaign copy must match approved business offers; the campaign studio is marketing content, not a discount engine. No generated media is bundled or charged to a third-party account.

| Asset | Recommended format | Destination |
|---|---|---|
| Approved logo | Transparent PNG or WebP | /admin/content → upload logo |
| Main cinematic brand film | Muted MP4/WebM, 16:9, short seamless loop | /admin/content → hero_video_url and hero_poster_url |
| Promotional banner | Wide editorial image, 16:9, no embedded text, optimized JPEG/WebP | /admin/campaigns → create campaign then upload artwork |
| Animated seasonal campaign | Muted MP4/WebM, 16:9, 5–8 seconds, poster | /admin/campaigns → approved video URL |
| Category artwork | Square optimized image, actual catalogue category | /admin/campaigns → category artwork upload |

Suggested Higgsfield creative briefs (use actual approved references where needed):
- Cinematic industrial campaign: close-up of clean machined metal surfaces and abstract concentric abrasive patterns, cool graphite and warm copper lighting, elegant editorial composition, no text or fake certifications, camera moves slowly, visually seamless loop.
- Product showcase: preserve exact dimensions, label and branding of supplied product photo; soft directional light, neutral workshop environment, careful dolly movement, no added product features or pricing.
- Category artwork: photograph actual products in that category, organized on a neutral surface, realistic materials and sizes, consistent restrained lighting, no text overlays.
- Seasonal promotion: industrial editorial textures with room for live HTML campaign copy; no invented discounts, delivery guarantees, brand marks or sale dates.

Export the approved assets, upload them or provide a stable direct HTTPS asset URL. The website handles logo reveal, campaign rotation, product ranking and shader fallback directly in Next.js. Avoid large videos on mobile; provide an optimized poster. Reduced-motion users receive static content. Full live video playback and the production build still require validation in the configured application.
