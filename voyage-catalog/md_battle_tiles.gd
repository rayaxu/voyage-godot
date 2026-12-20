extends RefCounted
# User MD Japan cartridge, Seville encounter. Plane B tiles $200..$27f.
# Each class has four 16x16 pictures. The other two headings use H-flip.
const PALETTE := [0, 165, 75, 438, 473, 484, 482, 186, 464, 511, 511, 14, 311, 511, 151, 73]
const SETS := [
	"aIb///+I9bu7j/W7/4/1/8xv9czKj/Wq/Ij1zPGI/xGI+EiEZviISPj/iIgf8Wb/qvqIz/r/SM/8/Ij/8cqI+P+I/CLxSP//+4iqEfs5IrufiCGymTP6koOI/5mIZpiD/69I9PH/hPgboYj4uys2+b8iiJSZ8jiTk/mIRIiTiIhoho+IhIiPSEiE/4+PiB/xb2bPzI+Ir6pPiM+q///PzP//+P+7X/i7u1+I//9fZviqX/j/z1/4qvxfiK8cX4jPr/EfEb9P/x+xj///K4nxEfKDu7uJg7vyg4j/g4hmiIgc8Uj////0+qqq+KIiIvYvLyKIHy+yM5+T84j0iIiIiIiI/2aISPWI/4j1//yI/8H8iMyq/ESqKvyIqyqPiCuy+P9IhL/7iEi7+4j4//9m+P/MiK/PrPjM8qz/HPKsLx+PSMvM/48c8h+P//8hT/8f/4S78Y+Iu7uZg5n/iGaZifKsL/vPzC+7////srv/hi+yu4j0/yI4g2n/iDSImYiIaIb/iISI9UhIhPWE/4j1//Fm/88cjxGsHI+qovyIu6L4/0iEv/uI+Lv7iL///2b/wf+I+KwcSB+soogfrLKI+P+IqsvxSMz/+4j/Ek85v7KYiLrymTPxn4OIj5mIZpiDz6tI9PHPhPgb8oj4v7I2SfiyiJSZ/ziTk4mIRIiTiIg=",
	"/4////uI9bv/j/W7zI/1/8pv9arMj/XM8Yj1EfKP/yKI+EiE9v+ISB/xiP/M/GbPqvqIz8z8SM8R8Yj4IvKI/x+PIv+xT/+vu4+quvs5L7KSiCuymTMhkoOI+pmIZpiD/y9IH6H/hL+7qoi/uyI2+bIiiJSZIjiTk/mIRIiTiIhohv+Ij4jM/0+Er8qPiPyv/GbKr/z/qq/x+szP//ERH///+P9f/7+7X//4/1/P9sxfr/iqX8/4zF8f+BH///j/r48fHx9P+v+xj/r/K4n6sfKDu7uJg7vyg4j/g4hmiIj//6/6qqovoiKy+PIvsvayL7/4Ei+/OJ+Z84g/iIiIiGiGj4iEiI//SIT//P+PrMzPb6r8qo/6r6KPz6qij6yr//9IhLtfiP+7X/i7///2///M+LGsqv/yz/ofL8/6//r7iK+r/E+vu//5rKsf+cz/IY//G/+Iu/GfOZmyiGaZ+R8sv68fIb+v//EvG/H//7K78Yi/Irsz+P8iiJOJmYiIaIb//4+I9RH/hPX/8Yj/zBxvqqr/j8z/HI//qhyPqqL4/0iEv/uI/7v7iL///2b/rKqIH//PSP+s+ogfrKKIH/yIqqLxSLvL/4iq//s58hKfiB+ymTO6koOI+5mIZp+DrKJI9MG7hPj/r4j4G/I2+b8SiJSZsjiTk/mIRIiTiIg=",
	"aIb/iISIX09IhPqPj4j6//tmX7+/iF//+ohfv6uIX/+IaEiE9v+ISL+viPj/rGb/z6z4u8/MuP8fEfi6/x+o+/+IXx/6SP+/q4jy8f+EHyKIiLH7OYgrk4iIkzmIZjmIL/L4H/8i9LrxIqj7Ev/2L7sRiPQjuziZmfOINDiJiIhohoaIhIiPSEiE+o+PiKz8/G+sqvzxrMr/+8EcL/sR8YhvSIT29YhI+M+IiPTPZoj49YiI+PVIRPj1iIj/9Yj/+/Lx/7FP//sfj/sh/4MqH5KDH68ziB//OIjzOYhmOYPyH/j7L/L08f//+BIR+/Yiu7szLy/yiPNmOYhEM5iIiGiGhoiEiIhISIRPhIiI/IhoZsqPiIiq/ESIqvr/iKzK+GhIhF+PiEj//4iI/6pm/1+v+LFfrx//X8+/L//B//u/j8Gqv0//wf/7//8ajx8R+4i7qz+DP/+IiDODiGaIiP8fL7+///QbG7/48fGrOb+/+jivqz+I+P8zmDSIiIiIaIb/j4SIv/v/hP/7G48v//9rL/Krj/ryH4qq//GPqvyI/0iE9l+ISP9fiPj7/GYf/6yI+/usSK//rIga8cGI/6GPzPEfShy/+4/xH085H7GYiBr7mTP7n4OIj5mIZpiD8cFIr78fhBob/4j/vxE2SfgbiJSZ/ziTk4mIRIiTiIg=",
	"aIaPiISI////hF+/v4j///Fmqr8fiPz/8Yhfv6+IX//4X0iEL/+I+P+s+L8f+rb/z//4sc+vGP//qvixH6qo//uIXx+6SP//r4j/+/iEEfuIiLI/g4j/k4iIM4OIZjmIH8z4G/vBtPr7/6j/GxH2+L+iiDTzr4iTNvOIRDiZiIhohoaIhIiPSEiE/4SIiKqPaGav+v+Pz6rx8c/K//v8HIj4SIRmX4hIj/+IiPX/ZvivX4j4r/pI9PWqiPj1qoj48vvx/7//8fIf+/+/8oG/H/GPr/L6g/Hxn4jx8YlmPz/1ykj/9cz0+88R+PH///YSsR/zIru/iC8i8zjzk5mIOGiGhoiEiIhISIRPhIiIj4hoZvqIiIisT0SIrPqIiM/6iGhI9G/4iF+PX4j/+v9mz6rPiP+v//hfz/8fX89fv1//iM+qv08frL+PEcH/+///Go/7EfuI+qE/gz//iWYzkx9fL///X/+/+/+/8fH7H7+/8TMfG7+Y8fmriPSIiIiIaIb1j4+I//L7j6z//4us+htvz/z/gfzxG4/K//+KqvGI/0iE//WISPv1iP///2b7+6yIH/+sSPH7rIgf/8yI+rGPqvGvSxy//4nxv085H7uYiBr7mTP7n4OIj5mIZpiD8cFIv78fhKu//4j5vxs2SfgbiJSZ/ziTk4mIRIiTiIg=",
	"aIb///+I96qqj/eq/4/3/1pv96paj/eq9Yj3VfWI/1WI+EiEZviISPj/iIhf9Wb/qvqIX/r/SF/19Yj/9VqI+P+I9SL8SP//8YiqzPE5IhGfiCwSmTP6koOI/5mIZpiD/69I9Pz/hPjBrIj4ESE2+R8iiJSZ8jiTk/mIRIiTiIhoho+IhIiPSEiE/4+PiF/1b2ZfWo+IX6pPiF+q//9fqv//+P+qf/iqqn+I//9/Zviqf/j/X3/4qvV/iK9Vf4hfr/xfVR9P/18cj///EY/8zPKJEREzgxHyiIj/k4hmiIhV9Uj////0+qqq+KIiIvYvLyKIzy8SiJ8zIpjziIiIiGiG/4iEiPdI/4T3//WI/1X1ZlWq9YiqqvWIqqqPiKqq+P9IhK/6iEiq+oj4//9m+P9ViK9fpfhV8qX/VfKlL1+PiKpa/09V8s+P//8sj//P/4gR/I+IERGZg5n/iGaZifKlL/FfVS8R////EhH/hi8SEYj0/yI4g2n/iDSImYiIaIb/iISI90hIhPeE/4j3//Vm/19aj1WlWo+qqvWIqqr4/0iEr/qI+Kr6iK///2b/Vf+I+KpVSF+qqohfpaqI+P+Iqlr8SFX/8Yj/wk85HxKYiBrymTP8n4OIj5mIZpiDX6pI9PxfhPjB8oj4HxI2SfgSiJSZ/ziTk4mIRIiTiIg=",
	"/4////qI96r/j/eqWo/3/1pv96pVj/dV9Yj3VfKP/yKI+EiE9v+ISF/1iP+q+mZfqvqIX1X1SF9V9Yj4IvKI/8+PIv8cT/+vEY+qGvE5LxKSiCESmTMskoOI+pmIZpiD/y9Iz6z/hB8RqogfESI2+RIiiJSZIjiTk/mIRIiTiIhohv+Ij4hV/0+Er1qPiPWv9WZar/X/qq/1+qqv//xVX///+P9//6+qf//4/39f9lV/r/iqf6/4qn9f+FX///j/r49fX89P+v8cj/r/EYn6HPKDERGJiBHyg4j/j4hmiIj//6/6qqovoiIS+PIvEvYSLx/4wi8fOJ+Z84g/iIiIiGiGj4iEiI//SIT/9f+PpVVfb6r1qo/6r6qPX6qqj6Wq//9IhKp/iP+qf/iq///2//9V+Bylqv/yX/rPL1/6//r6iK+q9U+vqv/5pVrP+VX/LI//wf+IEfyfOZkSiGaZ+V8lH69fJR+v//Uvwfz//xIR/IgfIhEz+P8iiJOJmYiIaIb//4+I98z/hPf/9Yj/VVVvqqr/j1X/VY//qlWPqqr4/0iEr/qI/6r6iK///2b/paqIX/9fSP+l+ohfpaqIX/WIqqr1SKpa/4iq//E58sKfiM8SmTMakoOI8ZmIZp+DpapI9FWqhPj/r4j4wfI2+R/CiJSZEjiTk/mIRIiTiIg=",
	"aIb/iISIf09IhPqPj4j6//Fmfx8fiH//+oh/H6GIf/+IaEiE9v+ISB+viPj/pWb/X6X4EV9VGP9fVfga/1+o8f+If8/6SP8foYjy/P+EzyKIiBzxOYghk4iIkzmIZjmIL/L4z/8i9Br8Iqjxwv/2LxHMiPQjETiZmfOINDiJiIhohoaIhIiPSEiE+o+PiKX19W+lqvX8pVr/8VVVL/FV9YhvSIT294hI+F+IiPRfZoj494iI+PdIRPj3iIj/94j/8fL1/xxP//HPj/Es/4Mqz5KDz68ziM//OIjzOYhmOYPyX/jxL/L0/P//+MLM8fYiEREzLy/yiPNmOYhEM5iIiGiGhoiEiIhISIRPhIiI9YhoZlqPiIiq9USIqvr/iKVa+GhIhH+PiEj//4iI/6pm/3+v+Bx/r8//f18fL/9V//Efj1WqH0//Vf/x///Kj8/M8YgRoT+DP/+IiDODiGaIiP9fLx8f//TBwR/4/PyhOR8f+jifoT+I+P8zmDSIiIiIaIb/j4SIH/H/hP/xwY8v//9hL/Khj/ryz4qq//yPqvWI/0iE9n+ISP9/iPjx9WbP/6WI8fGlSK//pYjK/KWI/6yPWvXPSlUf8Y/1z085zxyYiMrxmTPxn4OIj5mIZpiD/FVIrx9fhMrB/4j/H8w2SfjBiJSZ/ziTk4mIRIiTiIg=",
	"aIaPiISI////hH8fH4j///xmqh/PiPX//Ih/H6+If//4f0iEL/+I+P+l+B9f+hb/X//4HF+vyP//qvgcX6qo//GIf88aSP//n4j/8fiEzPGIiBI/g4j/k4iIM4OIZjmIX1X4wfFVFPrx/6j/wcz2+B+iiDTzr4iTNvOIRDiZiIhohoaIhIiPSEiE/4SIiKqPaGav+v+PX6r1/F9a//H1VYj4SIRmf4hIj/+IiPf/Zvivf4j4r/pI9PeqiPj3qoj48vH1/x//9fLP8f8f8owfz/yPr/L6g/z8n4j8/IlmPz/3Wkj/91X08V9V+Pz///bCHM/zIhEfiC8i8zjzk5mIOGiGhoiEiIhISIRPhIiIj4hoZvqIiIilT0SIpfqIiF/6iGhI9G/4iH+Pf4j/+v9mX6pfiP+v//h/X//Pf19/H3//iF+qH09fpR+PVVX/8f//yo/xzPGI+qw/gz//iWYzk19/L///f/8f8f8f/Pzxzx8f/DPPwR+Y/PmhiPSIiIiIaIb3j4+I//Lxj6r//4Gl+sFvX/r/jPX1wY9a//+KqvWI/0iE//eISPH3iP///2bx8aWIz/+lSPzxpYjP/6WI+hyPWvWvQVUf/4n1H085zxGYiMrxmTPxn4OIj5mIZpiD/FVIHx9fhKEf/4j5H8E2SfjBiJSZ/ziTk4mIRIiTiIg=",
]
const MIRROR := [false, true, true, false, false, false]
const VIEW := [0, 1, 2, 3, 2, 1]
const RB := [0, 32, 65, 98, 139, 172, 205, 238]
const G := [0, 32, 68, 101, 137, 170, 206, 238]

# The player and the enemy use the same four silhouettes.
# Indices verified with all 25 stock models on both sides.
const CLASSES := [0,0,0,0,0,0,0,0,0,0,1,0,0,0,0,1,1,0,2,2,3,2,3,2,2]
const HULLS := preload("res://data/native_shipyard.json")
const ALIASES := preload("res://sailing_weather.gd").LEGACY_CLASSES
const SEA_COLORS := [0, 472, 464, 473, 490, 88, 41, 187, 9, 36, 183, 482, 473, 383, 73, 511]
const WAVE := "sisrIiMiIjIyIzIjIiIiIrK7IiIiIiIzMyIzIiIiIiIisjIjuyIiMiIiIiIzIrsiIjMiIiIiMjMiIiIiuysiIisiIrKyMjIjIyIiIjIjIiIiIjIjKyIjsiIiIiIiuyIiIiIyIysiI7IiIiIiIyIrMjIjIiMiIiIiuyIiMyIiIiI="
const NUMBERS := "mQkAAKkJAACqmgCQqZkAkJkJAACpCQAAkAAAAAAAAACZAAAAqQkAAKmaAACpCQAAqQkAAKkJAACQAAAAAAAAAJkJAACqmgCQmpkAkKkJAACZmgAAqpoAkJmZAJAAAAAAmQkAAKqaAJCaCQCQqZoAAJoJAJCqmgCQmQkAAAAAAAAJCQAAmpoAkJqaAJCqmgCQmgkAkJoAAJAJAAAAAAAAAJkJAACqmgCQmZoAAKqaAJCaCQCQqpoAkJkJAAAAAAAAmQkAAKqaAJCZmgAAqpoAkJqaAJCqmgCQmQkAAAAAAACZCQAAqpoAkJqaAJCaCQCQqQkAAKkJAACQAAAAAAAAAJkJAACqmgCQmpoAkKqaAJCamgCQqpoAkJkJAAAAAAAAmQkAAKqaAJCamgCQqpoAkJoJAJCqmgCQmQkAAAAAAACZCQAA6QkAAO6eAJDpmQCQmQkAAOkJAACQAAAAAAAAAJkAAADpCQAA6Z4AAOkJAADpCQAA6QkAAJAAAAAAAAAAmQkAAO6eAJCemQCQ6QkAAJmeAADungCQmZkAkAAAAACZCQAA7p4AkJ4JAJDpngAAngkAkO6eAJCZCQAAAAAAAAkJAACengCQnp4AkO6eAJCeCQCQngAAkAkAAAAAAAAAmQkAAO6eAJCZngAA7p4AkJ4JAJDungCQmQkAAAAAAACZCQAA7p4AkJmeAADungCQnp4AkO6eAJCZCQAAAAAAAJkJAADungCQnp4AkJ4JAJDpCQAA6QkAAJAAAAAAAAAAmQkAAO6eAJCengCQ7p4AkJ6eAJDungCQmQkAAAAAAACZCQAA7p4AkJ6eAJDungCQngkAkO6eAJCZCQAAAAAAAA=="
const FLAG_COLORS := [0, 165, 75, 438, 292, 484, 402, 186, 40, 73, 511, 14, 311, 383, 151, 0]
const REGIONAL := preload("res://regional_ships.gd")
const REACH := 0
const NEXT := 1
const BOARD := 2
const FIRE := 4
const ARROW := 5
const SELECTED := 11
const SYMBOLS := [
	"AAAAAAkAmZmQAN3dCgmZmdkJAADZCQAA2QkAANkJAADZCQAA2QkAANkJAADZCQAACgmZmZAA3d0JAJmZAAAAAAAAAACZmQCQ3d0ACZmZkKAAAJCdAACQnQAAkJ0AAJCdAACQnQAAkJ0AAJCdAACQnZmZkKDd3QAJmZkAkAAAAAA=", # $2e4
	"AAAAAAkAmZmeALu76wmZmbkJAAC5CQAAuQkAALkJAAC5CQAAuQkAALkJAAC5CQAA6wmZmZ4Au7sJAJmZAAAAAAAAAACZmQCQu7sA6ZmZkL4AAJCbAACQmwAAkJsAAJCbAACQmwAAkJsAAJCbAACQm5mZkL67uwDpmZkAkAAAAAA=", # $2e8
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACQAAAJUACQBqmZwAo8kJAJnMlwDJnHcJyZl5CZAAkAAAAAAAAAkAAJCaCQCQapYAkFplCZCmWgkAWaqVAJmpWgCQmaoAAAA5AAAAkAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=", # $2ec
	"AAAAAAkAmZmeALu76wmZmbkJAAC5CQAAuQkAALkJCQC5CZUAuQlqmZwJo8m5CZnMlwnJnHcJyZl5CZmZkAAAAAAAAAmZmZCaubuQapaZkFplCZCmWgmQWaqVkJmpWpCbmaqQmwA5kJsAkJCbAACQm5mZkL67uwDpmZkAkAAAAAA=", # $2f0
	"AAAAAJkJmQl3CXeXdwmZeZcAAHl5CQCQeQkAAHkJAAB5CQAAeQkAAHkJAJCXAAB5dwmZeXcJd5eZAJkJAAAAAAAAAACQmQCZeXeQd5eZkHeXAAB5CQCQlwAAkJcAAJCXAACQlwAAkJcJAJCXlwAAeZeZkHd5d5B3kJkAmQAAAAA=", # $2f4
	"AAAAAJkAmZkRCREREQnZ3R0Jl90dCXfZHQl3lxkJd5kdCXfZHQl32R0Jd9kdCXfZEQmZ2REJERGZAJmZAAAAAAAAAACZmQCZERGQEd2dkBHdeZDRnXeQ0Xl3kNGZd5CRnXeQ0Z13kNGdd5DRnXeQ0Z2ZkBEREZARmZkAmQAAAAA=", # $2f8
	"AAAAAJkJmZkRCREREQmZ3R0Jl90dCdndHQmX3R0Jd9kdCXeXGQl3dxkJd3cdCXmXEQmd2REJERGZAJmZAAAAAAAAAACZmQCZERGQEZmZkJF3d5CRd3eQkXd3kJF3d5CRl3eQkdl5kJHdnZDR3d2Q0d3dkBEREZARmZmQmQAAAAA=", # $2fc
	"AAAAAJkAmZkRCREREQmd2R0JeZcZCXd3GQl3dx0Jd5cdCXfZHQmX3R0J2d0dCZfdEQmZ3REJERGZAJmZAAAAAAAAAACZmQCZERGQEd3dkBHd3ZDR3Z2Q0dl5kJGXd5CRd3eQkXd3kJF3d5CRd3eQkZmZkJEREZARmZkAmQAAAAA=", # $300
	"AAAAAJkAmZkRCREREQmZ2R0Jd9kdCXfZHQl32R0Jd9kZCXeZHQl3lx0Jd9kdCZfdEQnZ3REJERGZAJmZAAAAAAAAAACZmQCZERGQEZ2ZkBGdd5DRnXeQ0Z13kNGdd5DRmXeQkXl3kNGdd5DR3XmQ0d2dkBEREZARmZkAmQAAAAA=", # $304
	"AAAAAJkAmZkRCREREQnd3R0J3d0dCdndGQmXnRkJd3kZCXd3GQl3dxkJd3cZCXd3GQmZmREJERGZAJmZAAAAAAAAAACZmQCZERGQEZ3ZkBF5l5DRd3eQkXd3kJF5d5DRnXeQ0d15kNHdnZDR3XmQ0d2ZkBEREZARmZkAmQAAAAA=", # $308
	"AAAAAJkAmZkRCRERGQmZmRkJd3cZCXd3GQl3dxkJd3cZCXd5GQmXnR0J2d0dCd3dEQnd3REJERGZAJmZAAAAAAAAAACZmQCZERGQEd2ZkBHdeZDR3Z2Q0d15kNGdd5DReXeQ0Xd3kJF3d5CReZeQ0Z3ZkBEREZARmZkAmQAAAAA=", # $30c
	"qqqqqpmpmZkAqQAAAKkAAACpAAAAqQAAAKkAAACpAAAAqQAAAKkAAACpAAAAqQAAAKkAAACpAACZqZmZqqqqqqqqqqqZmZqZAACaAAAAmgAAAJoAAACaAAAAmgAAAJoAAACaAAAAmgAAAJoAAACaAAAAmgAAAJoAmZmamaqqqqo=", # $57c
]
static var _cache := {}
static var _hull_class := {}


static func marker(kind: int) -> Texture2D:
	var key := 150 + kind
	if not _cache.has(key):
		_cache[key] = _decode(SYMBOLS[kind], 0, 16, FLAG_COLORS, false, false, true)
	return _cache[key]



static func family(model: String) -> int:
	if _hull_class.is_empty():
		for i in HULLS.data.models.size():
			var hull: Dictionary = HULLS.data.models[i]
			_hull_class[hull.id] = CLASSES[i]
			_hull_class[hull.name] = CLASSES[i]
		for name: String in ALIASES:
			_hull_class[name] = CLASSES[ALIASES[name]]
		# New regional designs have no MD model number. Use the base
		# design if available, otherwise rig and crew determine the token.
		for id: String in REGIONAL.entries:
			var spec: Dictionary = REGIONAL.entries[id]
			var parent := int(spec.get("base_index", -1))
			var oars := bool(spec.get("rowing", 0))
			var weight := int(spec.crew) >= (320 if oars else 180)
			var icon := (2 if oars else 0) + int(weight)
			# Regional._index puts all prototypes before their variants.
			# A district design can also be the parent (e.g. 归帆号).
			var base := str(spec.get("base_id", ""))
			if not base.is_empty() and _hull_class.has(base):
				icon = _hull_class[base]
			elif parent >= 0 and parent < CLASSES.size():
				icon = CLASSES[parent]
			_hull_class[id] = icon
			_hull_class[spec.name] = icon
	return _hull_class.get(model, -1)


static func _decode(encoded: String, offset: int, side: int, palette: Array,
		mirror := false, hide_water := false, vertical := false) -> ImageTexture:
	var data := Marshalls.base64_to_raw(encoded)
	var image := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	for row in side:
		for col in side:
			var x := side - 1 - col if mirror else col
			var tile := (row >> 3) * (side >> 3) + (x >> 3)
			if vertical: tile = (x >> 3) * (side >> 3) + (row >> 3)
			var word := data.decode_u16(offset + 32 * tile + 4 * (row & 7) + 2 * ((x >> 2) & 1))
			var ink := (word >> (12 - 4 * (x & 3))) & 15
			# Ship tiles replace the three wave inks on plane B. Let the
			# water underneath show through, including storm tint and cursor.
			if ink == 0 or (hide_water and ink in [4, 6, 8]): continue
			var c: int = palette[ink]
			image.set_pixel(col, row, Color8(RB[c & 7], G[(c >> 3) & 7], RB[(c >> 6) & 7]))
	return ImageTexture.create_from_image(image)


static func sea() -> Texture2D:
	if not _cache.has("sea"): _cache.sea = _decode(WAVE, 0, 16, SEA_COLORS)
	return _cache.sea


static func number(slot: int, friendly: bool) -> Texture2D:
	if slot < 1 or slot > 10: return null
	var frame := slot - 1 + (0 if friendly else 10)
	var key := 100 + frame
	if not _cache.has(key): _cache[key] = _decode(NUMBERS, 32 * frame, 8, FLAG_COLORS)
	return _cache[key]


static func hull(model: String, face: int, friendly: bool) -> Texture2D:
	if face < 0 or face > 5: return null
	var index := family(model)
	if index < 0: return null
	if not friendly: index += 4
	var key := index * 6 + face
	if not _cache.has(key):
		_cache[key] = _decode(SETS[index], 128 * int(VIEW[face]), 16, PALETTE, MIRROR[face], true)
	return _cache[key]
