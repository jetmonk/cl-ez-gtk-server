;;;; Layer 3: events.
;;;;
;;;; GTK signals become generic functions: a click on a button calls (CLICKED button).
;;;; Their default methods run the handler given with an initarg like :ON-CLICK, with the
;;;; window, the widget and the event data (DESIGN.md 5.3). Subclasses can specialize
;;;; the generic functions instead.
;;;;
;;;; GTK-server reports signals only while it runs GTK's main loop, inside
;;;; gtk_server_callback. Pumping runs it and queues the events it reports; dispatching
;;;; calls the generic functions for queued events. The event loop thread pumps and
;;;; dispatches every 10 ms; any thread may pump (see DESIGN.md 6.2).

(in-package #:cl-ez-gtk-server)

;;; The events

(defparameter *events*
  '((:on-click   clicked          ((button "clicked")))
    (:on-activate activated       ((entry "activate") (spin "activate")
                                   (list-view "activate" :data :position)
                                   (list-box "row-activated" :data :row)
                                   (column-view "activate" :data :column-view-row)
                                   (search-entry "activate") (password-entry "activate")))
    (:on-toggle  toggled          ((toggle-button "toggled") (check "toggled")
                                   (switch "state-set" :returns-boolean t)
                                   (expander "notify::expanded")))
    (:on-change  changed          ((entry "changed") (spin "value-changed") (scale "value-changed")
                                   (drop-down "notify::selected")
                                   (list-view "notify::selected" :target list-view-selection)
                                   (list-box "selected-rows-changed")
                                   (column-view "notify::selected" :target column-view-selection)
                                   (notebook "notify::page") (calendar "day-selected")
                                   (search-entry "search-changed") (password-entry "changed")))
    (:on-close   close-requested  ((window "close-request" :returns-boolean t)))
    ;; Pointer and keyboard, on any widget, through GTK event controllers
    (:on-press   pointer-pressed  ((widget "pressed" :controller :click :data :click)))
    (:on-release pointer-released ((widget "released" :controller :click :data :click)))
    (:on-motion  pointer-moved    ((widget "motion" :controller :motion :data :pointer)))
    (:on-scroll  pointer-scrolled ((widget "scroll" :controller :scroll :data :scroll)))
    (:on-key     key-pressed      ((widget "key-pressed" :controller :key :data :key))))
  "Each event: its handler initarg, its generic function, and for each class that has it
the GTK signal. Classes are tried in order; the first one the widget is a TYPEP of wins.
:RETURNS-BOOLEAN marks signals whose callback must return FALSE so GTK goes on with its
default behavior, like closing the window or switching the switch. :CONTROLLER names
the GTK event controller whose signal it is, which is added to the widget when the event
is first connected. :TARGET names a function giving the object whose signal it is, when
that is not the widget itself (a list-view's selection). :DATA names the event data read when the event is pumped (EVENT-DATA).

Detailed signals like notify::selected, and the data of pointer and key events, need
gtk-server-jetmonk (\"Accept detailed signal names\", \"GTK4: pointer and key events
through event controllers\"). Older GTK-servers end with an error on detailed signals,
and report nonsense coordinates.")

(defun event-signal (object initarg)
  "The GTK signal for INITARG's event on OBJECT, and its options (:RETURNS-BOOLEAN,
:CONTROLLER, :DATA)."
  (let ((event (find initarg *events* :key #'first)))
    (loop for (class signal . options) in (third event)
          when (typep object class)
            return (values signal options))))

(defun event-generic-function (initarg)
  (second (find initarg *events* :key #'first)))

;;; Generic functions, one per event. Their default methods run the handler.

(defgeneric clicked (widget &key &allow-other-keys)
  (:documentation "A button was clicked.")
  (:method ((widget gtk-object) &rest data) (apply #'run-handler widget :on-click data)))

(defgeneric activated (widget &key &allow-other-keys)
  (:documentation "Enter was pressed in an entry or spin button, or a row of a list-view or
list-box or column-view was double-clicked or chosen with Enter; then the event data
:POSITION is its index, for a list-box :CHILD is the row's widget, and for a column-view
:ROW is the row (:POSITION is its index in ROWS).")
  (:method ((widget gtk-object) &rest data) (apply #'run-handler widget :on-activate data)))

(defgeneric toggled (widget &key &allow-other-keys)
  (:documentation "A toggle button, check button or switch was turned on or off, or an
expander was opened or closed.")
  (:method ((widget gtk-object) &rest data) (apply #'run-handler widget :on-toggle data)))

(defgeneric changed (widget &key &allow-other-keys)
  (:documentation "The text of an entry, the value of a spin button or scale, or the
selection of a drop-down, list-view, list-box or column-view changed; a notebook shows
another tab, a calendar another day; the text of a search or password entry changed (a
search entry waits a moment after the last key).")
  (:method ((widget gtk-object) &rest data) (apply #'run-handler widget :on-change data)))

(defgeneric pointer-pressed (widget &key &allow-other-keys)
  (:documentation "A mouse button was pressed on the widget. Event data: :X and :Y, in pixels
from the widget's top left corner; :BUTTON, 1 for the primary button; :MODIFIERS, the
modifier keys held down, like (:SHIFT :CONTROL).")
  (:method ((widget gtk-object) &rest data) (apply #'run-handler widget :on-press data)))

(defgeneric pointer-released (widget &key &allow-other-keys)
  (:documentation "A mouse button was released. Event data as for POINTER-PRESSED.")
  (:method ((widget gtk-object) &rest data) (apply #'run-handler widget :on-release data)))

(defgeneric pointer-moved (widget &key &allow-other-keys)
  (:documentation "The pointer moved over the widget. Event data: :X, :Y and :MODIFIERS.")
  (:method ((widget gtk-object) &rest data) (apply #'run-handler widget :on-motion data)))

(defgeneric pointer-scrolled (widget &key &allow-other-keys)
  (:documentation "The scroll wheel turned over the widget. Event data: :DIRECTION, one of
:UP, :DOWN, :LEFT and :RIGHT, and :MODIFIERS.")
  (:method ((widget gtk-object) &rest data) (apply #'run-handler widget :on-scroll data)))

(defgeneric key-pressed (widget &key &allow-other-keys)
  (:documentation "A key was pressed while the widget had the keyboard focus. Event data:
:KEY, a character like #\\a, or a keyword like :RETURN, :ESCAPE or :LEFT for other keys;
:KEYVAL, GDK's number for the key; :MODIFIERS.")
  (:method ((widget gtk-object) &rest data) (apply #'run-handler widget :on-key data)))

(defgeneric close-requested (window &key &allow-other-keys)
  (:documentation "The user asked to close the window. The window closes afterwards; a
handler cannot prevent that, because GTK-server answers the signal before Lisp sees it.")
  (:method ((window gtk-object) &rest data) (apply #'run-handler window :on-close data)))

;;; Handlers

(defun event-handler (object initarg)
  "The handler for INITARG's event (like :ON-CLICK) on OBJECT, or NIL."
  (cdr (assoc initarg (handlers object))))

(defun (setf event-handler) (function object initarg)
  "Set the handler for INITARG's event on OBJECT; NIL removes it."
  (let ((entry (assoc initarg (handlers object))))
    (if entry
        (setf (cdr entry) function)
        (push (cons initarg function) (handlers object))))
  (when function (connect-event object initarg))
  function)

(defun window-of (widget)
  "The window WIDGET is in: through the containers, or else through GTK's root widget."
  (loop for w = widget then (container w)
        while w
        when (typep w 'window) return w
        finally (return (and (typep widget 'widget) (gtk-object-handle widget)
                             (let ((root (root widget))) (and (typep root 'window) root))))))

(defun run-handler (widget initarg &rest data)
  "Call WIDGET's handler for INITARG with the window, the widget and DATA."
  (let ((handler (event-handler widget initarg)))
    (when handler
      (apply handler (window-of widget) widget data))))

(defmacro define-handler (name ((window-var window-class) &optional (widget-var nil widget-p) &rest keys)
                          &body body)
  "Define a handler method: NAME is called with the window, the widget and the event data
as keywords. Leave out what the handler does not use.

  (define-handler greet ((w greeter)) ...)
  (define-handler digit ((w calculator) button) ...)
  (define-handler paint ((w sketch) canvas &key x y) ...)"
  (let ((widget (if widget-p widget-var (gensym "WIDGET")))
        (keys (if (eq (first keys) '&key) (rest keys) keys)))
    `(progn
       (defgeneric ,name (window widget &key &allow-other-keys))
       (defmethod ,name ((,window-var ,window-class) ,widget &key ,@keys &allow-other-keys)
         (declare (ignorable ,widget))
         ,@body))))

;;; Connecting signals

(defun event-key (object initarg)
  (format nil "ezgtk-~d-~(~a~)" (gtk-object-handle object) (subseq (symbol-name initarg) 3)))

(defparameter +controller-constructors+
  '((:click "gtk_gesture_click_new") (:motion "gtk_event_controller_motion_new")
    (:key "gtk_event_controller_key_new") (:scroll "gtk_event_controller_scroll_new" 3))
  "Each kind of event controller: its constructor and the constructor's argument, if any
(3 is GTK_EVENT_CONTROLLER_SCROLL_BOTH_AXES).")

(defun ensure-controller (object kind)
  "The handle of OBJECT's event controller of KIND, added to it on first use."
  (or (cdr (assoc kind (controllers object)))
      (destructuring-bind (constructor &rest arguments) (cdr (assoc kind +controller-constructors+))
        (let ((controller (apply #'gtk-call constructor :pointer (mapcar (constantly :int) arguments) arguments)))
          (when (eq kind :click)
            ;; All mouse buttons, not only the primary one
            (gtk-call "gtk_gesture_single_set_button" :void '(:pointer :int) controller 0))
          ;; The widget owns the controller from now on
          (gtk-call "gtk_widget_add_controller" :void '(:widget :pointer) object controller)
          (push (cons kind controller) (controllers object))
          controller))))

(defun connect-event (object initarg)
  "Connect the GTK signal of INITARG's event on OBJECT, once."
  (unless (member initarg (connected-events object))
    (multiple-value-bind (signal options) (event-signal object initarg)
      (unless signal
        (error "~s has no ~(~a~) event." object (subseq (symbol-name initarg) 3)))
      (let* ((key (event-key object initarg))
             (connection (object-connection object))
             (controller (getf options :controller))
             (target (cond (controller (ensure-controller object controller))
                           ((getf options :target) (funcall (getf options :target) object))
                           (t (gtk-object-handle object)))))
        (call-gtk-expecting-ok (format nil "gtk_server_connect ~d ~a ~a~:[~; 1~]"
                                       target signal key (getf options :returns-boolean))
                               connection)
        (setf (gethash key (connection-event-keys connection))
              (list object (event-generic-function initarg) (getf options :data)))
        (push initarg (connected-events object))))))

(defun has-own-method-p (generic-function object)
  "True if OBJECT's class has a method for GENERIC-FUNCTION besides the default one."
  (> (length (compute-applicable-methods (fdefinition generic-function) (list object))) 1))

(defgeneric connect-events-for-new-object (object initargs)
  (:documentation "Store the handlers given as initargs, and connect the events that have a
handler or a method of the object's own. Called when OBJECT's GTK object was created."))

(defmethod connect-events-for-new-object ((object gtk-object) initargs)
  (loop for (initarg value) on initargs by #'cddr
        when (and value (find initarg *events* :key #'first))
          do (unless (event-signal object initarg)
               (error "~s has no ~(~a~) event, so ~s cannot be given." object (subseq (symbol-name initarg) 3) initarg))
             (push (cons initarg value) (handlers object)))
  (dolist (event *events*)
    (destructuring-bind (initarg generic-function classes) event
      (declare (ignore classes))
      (when (and (event-signal object initarg)
                 (or (event-handler object initarg) (has-own-method-p generic-function object)
                     ;; Windows always: DISPATCH-EVENTS forgets a window when it is closed
                     (and (eq initarg :on-close) (typep object 'window))))
        (connect-event object initarg)))))

;; Handler initargs are declared with the other toolkit initargs in objects.lisp; connecting
;; checks that the event exists. CREATE-GTK-OBJECT calls CONNECT-EVENTS-FOR-NEW-OBJECT.

;;; Pumping and dispatching

(defvar *handler-errors* :print
  "What happens when a handler signals an error: :PRINT prints it and goes on with the next
event; :DEBUG enters the debugger.")

(defparameter +modifiers+
  '((:shift . 1) (:control . 4) (:alt . 8) (:super . #x4000000) (:hyper . #x8000000) (:meta . #x10000000))
  "Modifier keys and their bits in GdkModifierType.")

(defun modifier-keywords (state)
  (loop for (keyword . bit) in +modifiers+
        when (logtest bit state) collect keyword))

(defun key-from-keyval (keyval)
  "A character for a key that types one, otherwise a keyword from GDK's name for the key."
  (let ((code (gtk-call "gdk_keyval_to_unicode" :int '(:int) keyval)))
    (if (and (>= code 32) (/= code 127))
        (code-char code)
        (let ((name (gtk-call "gdk_keyval_name" :string '(:int) keyval)))
          (if (string= name "")
              keyval
              (intern (string-upcase (substitute #\- #\_ name)) :keyword))))))

(defun event-data (kind connection)
  "The data of the event GTK-server reported last, as keyword arguments. GTK-server keeps
it only until the next event is reported, so it is read while pumping."
  (flet ((ask (command) (parse-integer-reply (call-gtk command connection) command)))
    (ecase kind
      ((nil) '())
      ;; The first argument of the signal, like the row of a list-view's activate
      (:position (list :position (ask "gtk_server_callback_value 1 INT")))
      ;; A list-box's GtkListBoxRow: its index, and the child the toolkit put in it
      (:row (let ((*connection* connection)
                  (row (ask "gtk_server_callback_value 1 POINTER")))
              (list :position (gtk-call "gtk_list_box_row_get_index" :int '(:pointer) row)
                    :child (find-object (gtk-call "gtk_list_box_row_get_child" :pointer '(:pointer) row)))))
      ;; The new state of a toggle or radio menu action (menus.lisp)
      ((:action-boolean :action-string)
       (let* ((*connection* connection)
              (variant (gtk-call "g_action_get_state" :pointer '(:pointer) (ask "gtk_server_callback_value 0 INT"))))
         (prog1 (list :state (if (eq kind :action-boolean)
                                 (gtk-call "g_variant_get_boolean" :bool '(:pointer) variant)
                                 (gtk-call "g_variant_get_string" :string '(:pointer :null) variant)))
           (gtk-call "g_variant_unref" :void '(:pointer) variant))))
      ;; A column-view's row: its index in ROWS (positions on screen change with sorting)
      (:column-view-row (column-view-row-data connection #'ask))
      (:click (list :x (ask "gtk_server_mouse 0") :y (ask "gtk_server_mouse 1")
                    :button (ask "gtk_server_mouse 2") :modifiers (modifier-keywords (ask "gtk_server_state"))))
      (:pointer (list :x (ask "gtk_server_mouse 0") :y (ask "gtk_server_mouse 1")
                      :modifiers (modifier-keywords (ask "gtk_server_state"))))
      (:scroll (list :direction (nth (ask "gtk_server_mouse 3") '(:up :down :left :right))
                     :modifiers (modifier-keywords (ask "gtk_server_state"))))
      (:key (let ((keyval (ask "gtk_server_key")))
              (list :key (let ((*connection* connection)) (key-from-keyval keyval))
                    :keyval keyval :modifiers (modifier-keywords (ask "gtk_server_state"))))))))

(defun pump (&optional (connection *connection*))
  "Run GTK's main loop until it is idle, and queue the events it reports. Returns the
number of events queued. Any thread may pump."
  (let ((count 0))
    (bt:with-recursive-lock-held ((connection-lock connection))
      (loop for reply = (call-gtk "gtk_server_callback update" connection)
            until (string= reply "0")
            do (let ((event (gethash reply (connection-event-keys connection))))
                 (cond ((null event))
                       ((eq (first event) :async)
                        ;; An asynchronous call ended (CALL-ASYNC): hand over its GAsyncResult
                        (funcall (second event) (parse-integer-reply (call-gtk "gtk_server_callback_value 1 POINTER" connection)
                                                                     "gtk_server_callback_value")))
                       (t
                        (destructuring-bind (object generic-function data-kind) event
                          (setf (connection-event-queue connection)
                                (append (connection-event-queue connection)
                                        (list (list* object generic-function (event-data data-kind connection))))))
                        (incf count))))))
    count))

(defun dispatch-events (&optional (connection *connection*))
  "Call the generic functions for the queued events, in order. The connection's lock is
held while a handler runs, so its calls are not interleaved with other threads' calls."
  (loop
    (let ((event (bt:with-recursive-lock-held ((connection-lock connection))
                   (pop (connection-event-queue connection)))))
      (unless event (return))
      (destructuring-bind (object generic-function &rest data) event
        (when (gtk-object-handle object)
          (bt:with-recursive-lock-held ((connection-lock connection))
            (call-event-function generic-function object data)
            ;; GTK destroys a closed window right after close-request, unless it only hides
            ;; it. The destroy signal itself cannot be used: it comes in the same call as
            ;; close-request, and GTK-server reports only the last event of a call.
            (when (and (eq generic-function 'close-requested)
                       (gtk-object-handle object)
                       (not (hide-on-close object)))
              (forget-object object))))))))

(defun call-event-function (generic-function object data)
  (if (eq *handler-errors* :debug)
      (apply generic-function object data)
      (handler-case (apply generic-function object data)
        (gtk-server-died (e) (error e))
        (error (e)
          (format *error-output* "~&;; Error in the ~(~a~) handler of ~s:~%;;   ~a~%"
                  generic-function object e)))))

(defun process-events (&optional (connection *connection*))
  "Pump and dispatch once in the current thread, then run the loop tasks. Returns the
seconds until a loop task wants to run again, or NIL."
  (pump connection)
  (dispatch-events connection)
  (run-loop-tasks connection))

;;; Loop tasks: work the event loop does besides events, like animations

(defun add-loop-task (function &optional (connection *connection*))
  "Make PROCESS-EVENTS call FUNCTION, without arguments, after dispatching. FUNCTION
returns the seconds until it wants to be called again, or NIL to be removed. The event
loop thread then calls it on time even when that is sooner than *POLL-INTERVAL*."
  (bt:with-recursive-lock-held ((connection-lock connection))
    (setf (connection-loop-tasks connection) (append (connection-loop-tasks connection) (list function))))
  function)

(defun remove-loop-task (function &optional (connection *connection*))
  (bt:with-recursive-lock-held ((connection-lock connection))
    (setf (connection-loop-tasks connection) (remove function (connection-loop-tasks connection))))
  nil)

(defun run-loop-tasks (connection)
  (let ((wait nil))
    (dolist (task (connection-loop-tasks connection))
      ;; An error ends the task, not the event loop, like an error in a handler
      (let ((seconds (if (eq *handler-errors* :debug)
                         (funcall task)
                         (handler-case (funcall task)
                           (gtk-server-died (e) (error e))
                           (error (e)
                             (format *error-output* "~&;; Error in a loop task, which is removed:~%;;   ~a~%" e)
                             nil)))))
        (if seconds
            (setf wait (if wait (min wait seconds) seconds))
            (remove-loop-task task connection))))
    wait))

(defun loop-sleep (wait)
  "Sleep until the next pump: *POLL-INTERVAL*, or less if a loop task is due sooner."
  (sleep (if wait (max 0 (min wait *poll-interval*)) *poll-interval*)))

;;; The event loop

(defvar *poll-interval* 0.01 "Seconds the event loop waits between pumps.")

(defun start-event-loop (&optional (connection *connection*))
  "Start the event loop thread for CONNECTION: it pumps and dispatches every
*POLL-INTERVAL* seconds until STOP-EVENT-LOOP or until GTK-server stops."
  (unless (connection-event-thread connection)
    (let ((error-output *error-output*)
          (handler-errors *handler-errors*))
      (setf (connection-event-loop-running connection) t
            (connection-event-thread connection)
            (bt:make-thread
             (lambda ()
               (let ((*connection* connection)
                     (*error-output* error-output)
                     (*handler-errors* handler-errors))
                 (handler-case
                     (loop while (connection-event-loop-running connection)
                           do (loop-sleep (process-events connection)))
                   (gtk-server-error () nil))))
             :name "ezgtk event loop"))))
  connection)

(defun stop-event-loop (&optional (connection *connection*))
  "Stop CONNECTION's event loop thread and wait for it, unless called from it."
  (let ((thread (connection-event-thread connection)))
    (when thread
      (setf (connection-event-loop-running connection) nil
            (connection-event-thread connection) nil)
      (unless (eq thread (bt:current-thread))
        (bt:join-thread thread))))
  nil)

(defun open-windows (&optional (connection *connection*))
  "The windows of CONNECTION that are not destroyed."
  (loop for object being the hash-values of (connection-objects connection)
        when (typep object 'window) collect object))

(defun run (&key (connection *connection*) (until (lambda () (null (open-windows connection)))))
  "Pump and dispatch in the current thread until UNTIL returns true, by default until no
window is open. For scripts; at the REPL the event loop thread does this."
  (loop until (funcall until)
        do (loop-sleep (process-events connection))))
