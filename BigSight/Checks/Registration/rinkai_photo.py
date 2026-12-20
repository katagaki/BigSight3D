from PIL import Image


def projection(corners, width, height):
    (x, y), (r, t), (a, b), (l, d) = corners
    u, v, w, z = r-a, l-a, t-b, d-b
    p, q = x-r+a-l, y-t+b-d
    g, h = (p*z-v*q)/(u*z-v*w), (u*q-w*p)/(u*z-v*w)
    return ((r*(1+g)-x)/width, (l*(1+h)-x)/height, x,
              (t*(1+g)-y)/width, (d*(1+h)-y)/height, y, g/width, h/height)


def rectify(image, corners, width, height, *, above=0, below=0):
    matrix = projection(corners, width, height)
    if above:
        a, b, c, d, e, f, g, h = matrix
        scale = 1-h*above
        matrix = tuple(value/scale for value in (a,b,c-b*above,d,e,f-e*above,g,h))
    return image.transform((width, height+above+below), Image.Transform.PERSPECTIVE, matrix, Image.Resampling.BICUBIC)
