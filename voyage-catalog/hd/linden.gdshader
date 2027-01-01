shader_type canvas_item;
render_mode unshaded;
// Stage coordinates are expressed in the same 1024-unit town as the actors.
// Preserve flecks of sun and leaf silhouettes, including at night, selectively
// thinning the denser leaf mass across the pilot's face and chest.
uniform vec2 captain=vec2(-2048.);
uniform float crowding=1.;
uniform vec2 walkers[6];
uniform int walker_count=0;
varying vec2 point;
void vertex(){point=VERTEX;}
void fragment(){
 vec4 c=COLOR;
 float half_light=smoothstep(.048,.395,c.g-c.b);
 float rake=length((point-captain)*vec2(1.31,.801));
 float see=1.-smoothstep(6.6,18.3,rake);
 float focus=see*(.704-.189*half_light)*min(1.42,1.+max(crowding-1.,0.)*.235);
 // A pedestrian still has collision. Let the player pick him out in the shade.
 float other=0.;
 for(int i=0; i<6; i++){
    if(i>=walker_count)break;
    float d=length((point-walkers[i])*vec2(1.27,.926));
    other=max(other,1.-smoothstep(5.,16.,d));
 }
 c.a=smoothstep(.045,.794,c.a)*(1.-max(min(.875,focus),other*(.59-.207*half_light)));
 COLOR=c;
}
