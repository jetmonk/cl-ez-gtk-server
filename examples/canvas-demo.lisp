;;;; Two canvas examples: a sketch pad and a bouncing ball.
;;;;
;;;;   (asdf:load-system "cl-ez-gtk-server/canvas")
;;;;   (load "examples/canvas-demo.lisp")
;;;;   (ezgtk-demo:sketch)     ; draw with the mouse; c clears, r/g/b change the colour
;;;;   (ezgtk-demo:bounce)     ; a ball bouncing at 60 frames per second

(defpackage #:ezgtk-demo
  (:use #:cl #:ezgtk)
  (:export #:sketch #:bounce))

(in-package #:ezgtk-demo)

(defun ensure-server ()
  (unless (and *connection* (connection-alive-p *connection*))
    (start-gtk-server)))

;;; The sketch pad

(define-window sketch-pad ()
  ((last-point :initform nil :accessor last-point
               :documentation "The last pointer position while drawing, or NIL.")
   (last-mid :initform nil :accessor last-mid
             :documentation "The midpoint between the last two positions, where the stroke drawn so far ends.")
   (colour :initform '(0 0 0) :accessor colour))
  (:title "Sketch: drag to draw, c clears, r g b k change the colour")
  (:layout
    (column
      (canvas :name pad :size '(600 400)
              :on-press 'pen-down :on-release 'pen-up :on-motion 'pen-move :on-key 'pen-key)
      (label :name status :label "Click the canvas, then type c, r, g, b or k" :halign :start :css-class "dim-label"))))

(defmethod initialize-instance :after ((w sketch-pad) &key)
  (clear-canvas (pad w))
  (refresh (pad w)))

;; GTK reports the pointer about once per frame, so a fast stroke has its points far
;; apart. Joining them with straight lines gives corners; instead, each new point adds a
;; curve from the previous midpoint to the new midpoint, bent towards the previous point.

(defun stroke-segment (w canvas from to)
  "Draw a line from FROM to TO, two (x . y) points, in W's colour."
  (with-canvas (canvas)
    (apply #'cairo:set-source-rgb (colour w))
    (cairo:set-line-width 3)
    (cairo:set-line-cap :round)
    (cairo:move-to (car from) (cdr from))
    (funcall to)
    (cairo:stroke)))

(defun midpoint (a b)
  (cons (/ (+ (car a) (car b)) 2) (/ (+ (cdr a) (cdr b)) 2)))

(define-handler pen-down ((w sketch-pad) canvas &key x y)
  (setf (last-point w) (cons x y)
        (last-mid w) (cons x y)))

(define-handler pen-move ((w sketch-pad) canvas &key x y)
  (let ((control (last-point w)))
    (when control
      (let* ((start (last-mid w))
             (end (midpoint control (cons x y))))
        ;; Cairo has cubic curves only: the quadratic curve START-CONTROL-END as a cubic one
        (flet ((towards-control (p) (cons (+ (car p) (* 2/3 (- (car control) (car p))))
                                          (+ (cdr p) (* 2/3 (- (cdr control) (cdr p)))))))
          (let ((c1 (towards-control start))
                (c2 (towards-control end)))
            (stroke-segment w canvas start
                            (lambda () (cairo:curve-to (car c1) (cdr c1) (car c2) (cdr c2) (car end) (cdr end))))))
        (setf (last-point w) (cons x y)
              (last-mid w) end)))))

(define-handler pen-up ((w sketch-pad) canvas &key x y)
  ;; The stroke ends at the last midpoint: finish it, or draw a dot for a click
  (when (last-point w)
    (stroke-segment w canvas (last-mid w) (lambda () (cairo:line-to x y))))
  (setf (last-point w) nil
        (last-mid w) nil))

(define-handler pen-key ((w sketch-pad) canvas &key key)
  (case key
    (#\c (clear-canvas canvas) (refresh canvas))
    (#\r (setf (colour w) '(0.8 0.1 0.1)))
    (#\g (setf (colour w) '(0.1 0.6 0.2)))
    (#\b (setf (colour w) '(0.1 0.3 0.8)))
    (#\k (setf (colour w) '(0 0 0))))
  (setf (label (status w)) (format nil "Key: ~s" key)))

(defun sketch ()
  "Open a sketch pad."
  (ensure-server)
  (open-window 'sketch-pad))

;;; The bouncing ball

(defun bounce (&key (fps 60))
  "Open a window with a ball bouncing at FPS frames per second; closing it stops."
  (ensure-server)
  (let* ((w (open-window 'window :title "Bounce"))
         (c (make-instance 'canvas :size '(400 300) :margin 12))
         (x 50d0) (y 50d0) (dx 3d0) (dy 2d0))
    (add-child w c)
    (animate c (lambda (canvas seconds)
                 (declare (ignore seconds))
                 (destructuring-bind (width height) (canvas-size canvas)
                   (when (or (< x 20) (> x (- width 20))) (setf dx (- dx)))
                   (when (or (< y 20) (> y (- height 20))) (setf dy (- dy)))
                   (incf x dx) (incf y dy)
                   (clear-canvas canvas 0.95 0.95 0.9)
                   (cairo:set-source-rgb 0.85 0.3 0.1)
                   (cairo:arc x y 20 0 (* 2 pi))
                   (cairo:fill-path)))
             :fps fps)
    w))
