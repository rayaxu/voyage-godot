// Dedicated Lisbon landmark in map pixels. The foot of the stair shares
// the engine's unchanged door axis. No part uses the terrain UV warp.
uniform sampler2D ferreiro : filter_linear_mipmap,repeat_disable;
uniform vec2 portal = vec2(816.,416.);
const vec2 CASA_PIVOT=vec2(768.,996.);
const vec2 CASA_SCALE=vec2(.205,.238);
const vec2 CASA_SIZE=vec2(1536.,1024.);
vec2 casa_local(vec2 where){
 return CASA_PIVOT+(where-portal)/CASA_SCALE;
}
float house_ink(vec2 loc,float lod){
 vec2 d=abs(loc-CASA_SIZE*.5);
 if(d.x>768.||d.y>512.)return 0.;
 float a=textureLod(ferreiro,loc/CASA_SIZE,lod).a;
 return smoothstep(.085,.91,a);
}
float house_occlusion(vec2 where,float feet_y){
 vec2 loc=casa_local(where);
 float at_steps=1.-smoothstep(209.,225.,abs(loc.x-768.));
 float bottom=portal.y-mix(64.,0.,at_steps);
 return (1.-smoothstep(bottom-2.,bottom+.5,feet_y))*house_ink(loc,1.35);
}
