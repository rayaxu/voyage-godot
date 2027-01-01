extends Node2D
## Child canvas on the original actor. Local coordinates are kept in the same
## units as its contact plane, including the indoor counter clip and bamboo.
var face:Texture2D
var art_rect:=Rect2()
var footing:=Vector2.ZERO
var indoor:=false
var sun:=-1
var mirror:=false
var head_flip:=false
var ink:=Color.WHITE
var silhouette:=""
var image_number:=-1
var waist:=0
var anchor_x:=.5

func show_pose(item:Texture2D, at:Vector2, h:float, pivot:float, reverse:bool, tone:Color, inside:bool, light:int=-1,split:int=0, fixed_flip:bool=false):
	var wide:float=h*item.get_width()/item.get_height()
	var x:float=at.x-wide*(1.-pivot if reverse else pivot)
	var rect:=Rect2(x,at.y-h,wide,h)
	if head_flip==fixed_flip and waist==split and face==item and art_rect==rect and ink==tone and reverse==mirror and light==sun:return
	sun=light
	waist=split
	head_flip=fixed_flip
	anchor_x=at.x-wide*(1.-pivot if fixed_flip else pivot)
	face=item
	footing=at
	art_rect=rect
	mirror=reverse
	ink=tone
	indoor=inside
	queue_redraw()
func _draw():
	if not face:return
	var rect:=art_rect
	if mirror:rect.size.x=-rect.size.x
	if indoor or sun!=-1:
		var h:=art_rect.size.y
		# A short contact shadow follows shoes. Cast the same silhouette as the
		# moving sprite across the street. Dawn and dusk point in opposite directions.
		if not indoor and sun!=3:
			var length:float=[-.54,.14,.56][sun]
			var floor_plane:=Transform2D(Vector2(1.,0.),Vector2(-length,-.144),footing)
			floor_plane.origin-=floor_plane.basis_xform(footing)
			draw_set_transform_matrix(floor_plane)
			draw_texture_rect(face,rect,false,Color(.044,.073,.112,.29))
		for i in 4:
			var centre:=footing+Vector2(.3,-.65)
			draw_set_transform(centre,0.,Vector2(1.,.295))
			draw_circle(Vector2.ZERO,h*(.137+.05*i),Color(.04,.033,.054,.165-.033*i),true,-1.,true)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	ink_pose(self,face,art_rect,mirror,head_flip,waist,anchor_x,ink)

# Immediate-mode cutscenes and ordinary street sprites must agree, including
# which cheek carries a scar or ornament on the second forward step.
static func ink_pose(canvas:CanvasItem,item:Texture2D,box:Rect2,flipped:bool,cap_flip:bool,divide:int,cap_x:float,modulate_color:Color):
	var body_rect:=box
	if flipped:body_rect.size.x=-body_rect.size.x
	if divide<=0 or flipped==cap_flip or not item is AtlasTexture:
		canvas.draw_texture_rect(item,body_rect,false,modulate_color)
		return
	var src:Rect2=item.region
	var top_h:float=box.size.y*(float(divide)/src.size.y)
	var head:=Rect2(cap_x,box.position.y,box.size.x,top_h)
	if cap_flip:head.size.x=-head.size.x
	var feet:=Rect2(body_rect.position.x,body_rect.position.y+top_h,body_rect.size.x,box.size.y-top_h)
	canvas.draw_texture_rect_region(item.atlas,head,Rect2(src.position,Vector2(src.size.x,divide)),modulate_color)
	canvas.draw_texture_rect_region(item.atlas,feet,Rect2(src.position+Vector2(0,divide),src.size-Vector2(0,divide)),modulate_color)
