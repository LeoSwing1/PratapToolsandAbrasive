/** Existing public editorial images and generic category illustrations only, never exact-model claims. */
const artwork:Record<string,string>={
 drills:'/marketplace/category-drills.svg',hammers:'/marketplace/category-hammers.svg',grinders:'/marketplace/category-grinders.svg',cutters:'/marketplace/category-cutters.svg',saws:'/marketplace/category-saws.svg',
 'rotary-hammers':'/marketplace/category-hammers.svg','demolition-hammers':'/marketplace/category-hammers.svg',
 'automotive-tools':'/marketplace/hand-tools.webp',accessories:'/marketplace/abrasives.webp','spare-parts':'/marketplace/hardware.webp'
};
export function categoryArtwork(slug:string){return artwork[slug]??null;}
