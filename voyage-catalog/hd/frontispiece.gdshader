shader_type canvas_item;
render_mode unshaded;
uniform sampler2D ship_image : filter_linear_mipmap,repeat_disable;
uniform sampler2D title_image : filter_linear_mipmap,repeat_disable;
uniform vec4 ship_rect;
uniform vec4 title_rect;
uniform float span : hint_range(0.0,2500.0) = 0.;
uniform float broad = .825;
float noise(vec2 q){
	vec3 cell=fract(vec3(q.x,q.y,q.x)*vec3(.1345,.107,.156));
	cell+=dot(cell,cell.yzx+19.124);
	return fract((cell.x+cell.y)*cell.z);
}
float ripple(vec2 u){
	vec2 p=floor(u);
	vec2 f=fract(u);
	f=f*f*(3.-2.*f);
	return mix(mix(noise(p),noise(p+vec2(1,0)),f.x),mix(noise(p+vec2(0,1)),noise(p+vec2(1,1)),f.x),f.y);
}
float inside(vec2 p){
	return step(0.,p.x)*step(p.x,1.)*step(0.,p.y)*step(p.y,1.);
}
vec3 woodcut(vec2 pos,float day){
	vec2 uv=vec2((pos.x-.5)/broad+.5,1.+(pos.y-.726)/.665);
	vec4 ship=texture(ship_image,ship_rect.xy+clamp(uv,vec2(0.),vec2(1.))*ship_rect.zw);
	float val=dot(ship.rgb,vec3(.299,.587,.114));
	vec3 cool=vec3(.158,.244,.463)*val*val+vec3(.002,.013,.088)*val;
	float shine=smoothstep(.4,1.,val);
	vec3 gold=ship.rgb*vec3(1.17,1.18,1.10)+vec3(.14,.115,.040)*shine;
	return mix(cool,gold,day)*ship.a*inside(uv);
}
vec4 mark(vec2 p){
	vec4 label=texture(title_image,title_rect.xy+clamp(p,vec2(0.),vec2(1.))*title_rect.zw);
	label.a*=inside(p);
	return label;
}
void fragment(){
	float t=(span-1440.)/60.;
	vec2 p=UV;
	float x=p.x-.5;
	float fall=smoothstep(2244.,2280.,span);
	float night=smoothstep(1442.,1468.,span)*(1.-fall);
	float day=smoothstep(1646.,1682.,span);
	float side=1.-smoothstep(.395,.499,abs(x));
	float horizon=.69;
	float sun=1.-smoothstep(.0,.56,abs(x-.015));
	float halo=exp(-27.*abs(p.y-horizon));
	float light=smoothstep(1542.,1663.,span);
	vec3 sky=mix(vec3(.013,.110,.62),vec3(1.,.64,.145),day);
	vec3 back=side*(.22+.78*sun)*sky*halo*light*(.66+.3*sun);
	vec3 boat=woodcut(p,day);
	float silhouette=smoothstep(.0,.024,boat.r+boat.b);
	vec3 canvas=back*(1.-.96*silhouette)+boat;
	float d=(p.y-.72)/.23;
	float water=1.-smoothstep(.025,1.,d);
	vec2 xy=vec2(p.x*13.,p.y*168.);
	float r=ripple(xy+vec2(.32*t,-t))-.5;
	float s=ripple(xy*vec2(4.43,1.8)+vec2(-1.06*t,-t*2.2))-.5;
	float waves=r*.74+s*.66;
	vec2 reflected=vec2(p.x+waves*(.04+.25*max(.0,d)),.716-d*.645+waves*.092);
	vec3 glass=woodcut(reflected,day);
	vec3 sea=vec3(.08,.22,.62)*(.7+waves)*(.69-.35*day);
	sea+=mix(vec3(.27,.11,.56),vec3(.92,.535,.128),day)*sun*(waves+.147);
	sea+=vec3(1.,.95,.74)*smoothstep(.18,.413,waves)*(.45+.55*sin(p.x*18.+t*.68));
	sea=max(sea,vec3(0.));
	float mark_light=smoothstep(1790.,1930.,span);
	vec4 logo=mark(vec2(.5+(p.x-.5)/.875,.5+(p.y-.425)/.294));
	sea+=vec3(.4,.035,.49)*mark_light*(1.-d)*sun*clamp(waves*4.,0.,1.);
	sea+=glass*(.53+r*.44);
	float show=night*side;
	vec3 result=mix(canvas,sea*water*water,smoothstep(.715,.731,p.y))*night;
	result*=mix(side,1.,silhouette);
	if(p.y>.938){result=vec3(0.);}
	// A thin sunbeam traces the line of the original bright horizon.
	result+=exp(-456.*abs(p.y-.693))*sky*light*side*night*(1.-silhouette)*.79;
	// The wordmark is revealed on the key beats of the Japanese intro.
	float wipe=(span-1781.)/143.;
	float height=abs(p.y-.425)*5.;
	float ink=smoothstep(height+sin(floor(p.y*54.)*7.)*.12-.13,height+.08,wipe);
	float brilliance=1.-smoothstep(2269.,2324.,span)+smoothstep(2390.,2478.,span);
	vec3 metal=logo.rgb*mix(vec3(.285,.345,.595),vec3(1.),brilliance);
	float ray=(span-1912.)/127.;
	ray=.5+.72*(ray-.5);
	metal+=vec3(1.,1.,.77)*exp(-abs(p.x-p.y*.192-(ray-.128))*84.)*.67;
	result=mix(result,metal,ink*logo.a);
	COLOR=vec4(result,1.);
}
