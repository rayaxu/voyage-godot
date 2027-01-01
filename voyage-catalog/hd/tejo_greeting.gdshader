shader_type canvas_item;
render_mode unshaded;
// The HD vestibule and open workshops use this projected gap. No changes to stage
// positions, input, the MD replay, or the underlying Sprite2D offset.
uniform float stand_back = 0.0;
void vertex(){ VERTEX.y += stand_back; }
