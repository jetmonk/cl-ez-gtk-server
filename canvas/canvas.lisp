;;;; The canvas: a picture showing pixels that Lisp draws (DESIGN.md 9).
;;;;
;;;;   (defvar *c* (make-instance 'canvas :size '(400 300)))
;;;;   (with-canvas (*c*)                     ; binds cairo:*context*, refreshes afterwards
;;;;     (cairo:set-source-rgb 0.2 0.4 0.8)
;;;;     (cairo:rectangle 10 10 100 50)
;;;;     (cairo:fill-path))
;;;;
;;;; GTK-server creates a memory mapped buffer (gtk_server_mmap_create); Lisp maps the same
;;;; file and draws into it with Cairo, at native speed. REFRESH turns the buffer into a
;;;; texture and shows it: three GTK-server calls and a pump, however much was drawn.

(in-package #:cl-ez-gtk-server)

(defclass canvas (picture)
  ((size :initarg :size :initform '(256 256) :reader canvas-size
         :documentation "Width and height in pixels, given when the canvas is created.")
   (buffer :initform nil :documentation "GTK-server's handle for the buffer.")
   (pixels :initform nil :reader canvas-pixels
           :documentation "A foreign pointer to the pixels: 4 bytes each, B G R A with
premultiplied alpha (Cairo's ARGB32), CANVAS-STRIDE bytes per row.")
   (byte-count :initform 0)
   (surface :initform nil :reader canvas-surface :documentation "The Cairo image surface on the pixels.")
   (context :initform nil :reader canvas-context :documentation "A Cairo context for the surface."))
  (:default-initargs
   ;; The widget gets the size of the picture, so that pointer coordinates are pixels
   :can-shrink nil :halign :center :valign :center)
  (:documentation "A picture showing pixels drawn in Lisp, with Cairo or directly. Draw,
then REFRESH. Pointer events (:ON-PRESS, :ON-MOTION, ...) come with pixel coordinates;
key events need the keyboard focus, which a canvas with :ON-KEY takes when clicked."))

(defun canvas-width (canvas) (first (canvas-size canvas)))
(defun canvas-height (canvas) (second (canvas-size canvas)))
(defun canvas-stride (canvas) (* 4 (canvas-width canvas)))

;;; Mapping GTK-server's buffer

(defconstant +o-rdwr+ 2)
(defconstant +prot-read-write+ 3)
(defconstant +map-shared+ 1)

(defun map-file (path byte-count)
  "Map BYTE-COUNT bytes of the file PATH into memory, shared with other processes."
  (let ((fd (cffi:foreign-funcall "open" :string path :int +o-rdwr+ :int)))
    (when (minusp fd) (error "Cannot open the canvas buffer ~a." path))
    (unwind-protect
         (let ((pointer (cffi:foreign-funcall "mmap" :pointer (cffi:null-pointer) :size byte-count
                                              :int +prot-read-write+ :int +map-shared+ :int fd :long 0
                                              :pointer)))
           ;; MAP_FAILED is (void *) -1
           (when (= (cffi:pointer-address pointer) (ldb (byte 64 0) -1))
             (error "Cannot map the canvas buffer ~a." path))
           pointer)
      (cffi:foreign-funcall "close" :int fd :int))))

(defmethod apply-toolkit-initargs :after ((canvas canvas) initargs)
  (declare (ignore initargs))
  (destructuring-bind (width height) (canvas-size canvas)
    (check-type width (integer 1))
    (check-type height (integer 1))
    (let* ((byte-count (* (canvas-stride canvas) height))
           (reply (call-gtk (format nil "gtk_server_mmap_create ~d" byte-count) (object-connection canvas)))
           (parts (uiop:split-string reply :separator " ")))
      (unless (= (length parts) 3)
        (error 'gtk-server-protocol-error :command "gtk_server_mmap_create" :reply reply
                                          :expected "a handle, a path and an address"))
      (with-slots (buffer pixels surface context) canvas
        (setf buffer (parse-integer (first parts))
              (slot-value canvas 'byte-count) byte-count
              pixels (map-file (second parts) byte-count)
              surface (cairo:create-image-surface-for-data pixels :argb32 width height (canvas-stride canvas))
              context (cairo:create-context surface)))))
  (refresh canvas :pump nil))

(defmethod object-forgotten ((canvas canvas))
  (with-slots (buffer pixels byte-count surface context) canvas
    (when context (cairo:destroy context) (setf context nil))
    (when surface (cairo:destroy surface) (setf surface nil))
    (when pixels
      (cffi:foreign-funcall "munmap" :pointer pixels :size byte-count :int)
      (setf pixels nil))
    (when buffer
      (let ((connection (object-connection canvas)))
        (when (connection-alive-p connection)
          (call-gtk (format nil "gtk_server_mmap_free ~d" buffer) connection)))
      (setf buffer nil))))

;;; Showing what was drawn

(defun refresh (canvas &key (pump t))
  "Show what was drawn on CANVAS. With PUMP true (the default), GTK's main loop runs once,
so the picture reaches the screen at once instead of at the next poll."
  (let ((connection (object-connection canvas)))
    (unless (canvas-surface canvas)
      (error "~s was destroyed." canvas))
    (cairo:surface-flush (canvas-surface canvas))
    (with-gui (connection)
      ;; The texture is a copy of the pixels; the picture keeps a reference to it
      (let ((texture (parse-integer-reply
                      (call-gtk (format nil "gtk_server_mmap_texture ~d ~d ~d ~d BGRA_PREMULTIPLIED"
                                        (slot-value canvas 'buffer) (canvas-width canvas)
                                        (canvas-height canvas) (canvas-stride canvas))
                                connection)
                      "gtk_server_mmap_texture")))
        (gtk-call "gtk_picture_set_paintable" :void '(:widget :pointer) canvas texture)
        (gtk-call "g_object_unref" :void '(:pointer) texture))
      (when pump (pump connection))))
  canvas)

(defmacro with-canvas ((canvas) &body body)
  "Run BODY with cairo:*context* drawing on CANVAS, then REFRESH it."
  (let ((c (gensym "CANVAS")))
    `(let* ((,c ,canvas)
            (cairo:*context* (canvas-context ,c)))
       (multiple-value-prog1 (progn ,@body)
         (refresh ,c)))))

(defun clear-canvas (canvas &optional (red 1) (green 1) (blue 1) (alpha 1))
  "Fill CANVAS with a colour, white by default. Does not refresh."
  (let ((cairo:*context* (canvas-context canvas)))
    (cairo:save)
    (cairo:set-source-rgba red green blue alpha)
    (cairo:set-operator :source)
    (cairo:paint)
    (cairo:restore)))

;;; Keyboard focus

(defmethod connect-events-for-new-object :after ((canvas canvas) initargs)
  (declare (ignore initargs))
  ;; A picture does not take the keyboard focus by itself: let a click give it
  (when (member :on-key (connected-events canvas))
    (setf (focusable canvas) t)
    (connect-event canvas :on-press)))

(defmethod pointer-pressed :before ((canvas canvas) &key)
  (when (member :on-key (connected-events canvas))
    (gtk-call "gtk_widget_grab_focus" :bool '(:widget) canvas)))

;;; Animation

(defclass animation ()
  ((canvas :initarg :canvas :reader animation-canvas)
   (function :initarg :function)
   (period :initarg :period)
   (start :initform (get-internal-real-time))
   (next :initform (get-internal-real-time))
   (task :initform nil)
   (running :initform t :reader animation-running-p))
  (:documentation "A running ANIMATE."))

(defun seconds-since (time)
  (/ (- (get-internal-real-time) time) internal-time-units-per-second))

(defun animation-step (animation)
  "The loop task of ANIMATION: draw and refresh when a frame is due. Returns the seconds
until the next frame, or NIL when the animation is over."
  (with-slots (canvas function period start next running) animation
    ;; Hold the lock for the whole frame, so the canvas cannot be destroyed halfway
    (with-gui ((object-connection canvas))
      (when (and running (gtk-object-handle canvas))
        (let ((now (get-internal-real-time))
              (period-units (round (* period internal-time-units-per-second))))
          (when (>= now next)
            (let ((result (if (eq *handler-errors* :debug)
                              (call-animation-function function canvas start)
                              (handler-case (call-animation-function function canvas start)
                                (gtk-server-died (e) (error e))
                                (error (e)
                                  (format *error-output* "~&;; Error in the animation of ~s, which stops:~%;;   ~a~%" canvas e)
                                  :stop)))))
              (when (eq result :stop)
                (setf running nil)
                (return-from animation-step nil)))
            ;; Keep the pace; after a delay, go on from now instead of catching up
            (setf next (if (> (- now next) period-units) (+ now period-units) (+ next period-units))))
          (max 0 (/ (- next (get-internal-real-time)) internal-time-units-per-second)))))))

(defun call-animation-function (function canvas start)
  (let ((cairo:*context* (canvas-context canvas)))
    (prog1 (funcall function canvas (float (seconds-since start) 1d0))
      (when (gtk-object-handle canvas)
        (refresh canvas)))))

(defun animate (canvas function &key (fps 60))
  "Call FUNCTION with CANVAS and the seconds since the animation started, FPS times a
second, with cairo:*context* drawing on CANVAS, and refresh the canvas after each call.
FUNCTION runs in the event loop (or wherever PROCESS-EVENTS or RUN runs), between
handlers, so it must take well under a frame's time. The animation stops when FUNCTION
returns :STOP, with STOP-ANIMATION, or when the canvas is destroyed. Returns the
animation."
  (check-type fps (real (0)))
  (let ((animation (make-instance 'animation :canvas canvas :function function :period (/ 1 fps))))
    (setf (slot-value animation 'task)
          (add-loop-task (lambda () (animation-step animation)) (object-connection canvas)))
    animation))

(defun stop-animation (animation)
  "Stop ANIMATION, which ANIMATE returned."
  (with-slots (canvas task running) animation
    (setf running nil)
    (remove-loop-task task (object-connection canvas)))
  nil)

(export '(canvas canvas-size canvas-width canvas-height canvas-stride canvas-pixels
          canvas-surface canvas-context refresh with-canvas clear-canvas
          animate stop-animation animation animation-canvas animation-running-p))
