;;;; Dialogs: choosing files, colours and fonts, and asking questions.
;;;;
;;;;   (choose-file)                                   ; => #p"/Users/me/notes.txt" or NIL
;;;;   (choose-file :mode :save :name "untitled.txt")
;;;;   (ask-question "Save the changes?" :buttons '("Cancel" "Discard" "Save"))   ; => "Save"
;;;;   (choose-color :initial "#3366cc")               ; => (0.2 0.4 0.8 1.0)
;;;;
;;;; GTK4's dialogs (GtkFileDialog, GtkAlertDialog, GtkColorDialog, GtkFontDialog) are
;;;; asynchronous: they report the answer to a GAsyncReadyCallback. GTK-server has one
;;;; (gtk-server-jetmonk, "Asynchronous calls"), which reports the end of the call like a
;;;; signal. These functions wait for it, running the event loop meanwhile, so they can be
;;;; called from a handler or from the REPL, and return the answer.

(in-package #:cl-ez-gtk-server)

;;; Asynchronous calls

(defvar *async-counter* 0)

(defun call-async (start &optional (connection *connection*))
  "Start an asynchronous GTK call and wait for it to end. START is called with the
callback and user data pointers that the call takes; it must start the call. Events are
pumped and dispatched meanwhile. Returns the GAsyncResult, for the call's _finish
function; the caller must unref it."
  (let* ((key (format nil "ezgtk-async-~d" (incf *async-counter*)))
         (reply (call-gtk (format nil "gtk_server_async ~a" key) connection))
         (parts (uiop:split-string reply :separator " "))
         (result nil))
    (unless (= (length parts) 2)
      (error 'gtk-server-protocol-error :command "gtk_server_async" :reply reply
                                        :expected "a callback and user data"))
    (setf (gethash key (connection-event-keys connection))
          (list :async (lambda (r) (setf result r))))
    (unwind-protect
         (let ((*connection* connection))
           (funcall start (parse-integer (first parts)) (parse-integer (second parts)))
           (loop until result
                 do (loop-sleep (process-events connection))))
      (remhash key (connection-event-keys connection)))
    result))

(defvar *dialog-cancellable* nil
  "A GCancellable passed to the dialogs, or NIL. The tests use a cancelled one to end
dialogs without a user.")

(defun default-dialog-parent ()
  "The active window, which a dialog is shown over, or NIL."
  (find-if (lambda (w) (gtk-call "gtk_window_is_active" :bool '(:widget) w))
           (open-windows)))

(defmacro with-dialog ((var constructor &rest arguments) &body body)
  "Create a dialog object with the C function CONSTRUCTOR, run BODY with VAR bound to it,
and unref it afterwards."
  `(let ((,var (gtk-call ,constructor :pointer '(,@(mapcar (constantly :string) arguments)) ,@arguments)))
     (unwind-protect (progn ,@body)
       (gtk-call "g_object_unref" :void '(:pointer) ,var))))

(defun run-dialog (dialog start finish result-type parent &rest start-arguments)
  "Call START (a C function name) on DIALOG with PARENT, START-ARGUMENTS (pointers), a
cancellable, a callback and its data; wait; return what FINISH gives."
  (let ((result (call-async (lambda (callback data)
                              (apply #'gtk-call start :void
                                     `(:pointer :widget ,@(mapcar (constantly :pointer) start-arguments)
                                                :pointer :pointer :pointer)
                                     dialog parent
                                     (append start-arguments (list *dialog-cancellable* callback data)))))))
    (unwind-protect (gtk-call finish result-type '(:pointer :pointer :null) dialog result)
      (gtk-call "g_object_unref" :void '(:pointer) result))))

;;; Files

(defun file-path (file)
  "The path of the GFile FILE, as a Lisp pathname; unrefs FILE."
  (unwind-protect (uiop:parse-native-namestring (take-string (gtk-call "g_file_get_path" :pointer '(:pointer) file)))
    (gtk-call "g_object_unref" :void '(:pointer) file)))

(defun choose-file (&key (mode :open) title folder name filters (parent (default-dialog-parent)))
  "Let the user choose a file, and return its pathname, or NIL if the dialog was cancelled.
MODE is :OPEN, :SAVE, :FOLDER (returns a directory pathname) or :OPEN-MULTIPLE (returns
a list of pathnames). FOLDER is the directory to start in, NAME the suggested file name
for :SAVE. FILTERS is a list of (\"Text files\" \"*.txt\" \"*.md\"): a name and patterns.
The dialog is shown over PARENT, by default the active window."
  (check-type mode (member :open :save :folder :open-multiple))
  (with-dialog (dialog "gtk_file_dialog_new")
    (when title (gtk-call "gtk_file_dialog_set_title" :void '(:pointer :string) dialog title))
    (when folder
      (let ((file (gtk-call "g_file_new_for_path" :pointer '(:string)
                            (uiop:native-namestring (uiop:ensure-directory-pathname folder)))))
        (gtk-call "gtk_file_dialog_set_initial_folder" :void '(:pointer :pointer) dialog file)
        (gtk-call "g_object_unref" :void '(:pointer) file)))
    (when name (gtk-call "gtk_file_dialog_set_initial_name" :void '(:pointer :string) dialog name))
    (when filters
      (let ((store (gtk-call "g_list_store_new" :pointer '(:long) (gtk-call "gtk_file_filter_get_type" :long '()))))
        (dolist (f filters)
          (destructuring-bind (filter-name &rest patterns) f
            (let ((filter (gtk-call "gtk_file_filter_new" :pointer '())))
              (gtk-call "gtk_file_filter_set_name" :void '(:pointer :string) filter filter-name)
              (dolist (p patterns) (gtk-call "gtk_file_filter_add_pattern" :void '(:pointer :string) filter p))
              (gtk-call "g_list_store_append" :void '(:pointer :pointer) store filter)
              (gtk-call "g_object_unref" :void '(:pointer) filter))))
        (gtk-call "gtk_file_dialog_set_filters" :void '(:pointer :pointer) dialog store)
        (gtk-call "g_object_unref" :void '(:pointer) store)))
    (flet ((run (start finish) (run-dialog dialog start finish :pointer parent)))
      (ecase mode
        (:open (let ((file (run "gtk_file_dialog_open" "gtk_file_dialog_open_finish")))
                 (and file (file-path file))))
        (:save (let ((file (run "gtk_file_dialog_save" "gtk_file_dialog_save_finish")))
                 (and file (file-path file))))
        (:folder (let ((file (run "gtk_file_dialog_select_folder" "gtk_file_dialog_select_folder_finish")))
                   (and file (uiop:ensure-directory-pathname (file-path file)))))
        (:open-multiple
         (let ((files (run "gtk_file_dialog_open_multiple" "gtk_file_dialog_open_multiple_finish")))
           (when files
             (unwind-protect
                  (loop for i below (gtk-call "g_list_model_get_n_items" :int '(:pointer) files)
                        collect (file-path (gtk-call "g_list_model_get_item" :pointer '(:pointer :int) files i)))
               (gtk-call "g_object_unref" :void '(:pointer) files)))))))))

;;; Questions and messages

(defun ask-question (message &key detail (buttons '("OK")) default cancel (parent (default-dialog-parent)))
  "Show MESSAGE, and DETAIL in smaller text below it, with BUTTONS (a list of labels), and
return the label of the button the user chose. DEFAULT is the label of the button that
Enter chooses, by default the last one. CANCEL is the label returned when the dialog is
closed without a choice, with Escape for example; without one, that returns NIL."
  (flet ((index (label) (and label (or (position label buttons :test #'equal)
                                       (error "~s is not one of the buttons ~s." label buttons)))))
    (let ((dialog (call-gtk-function (cached-gtk-function "gtk_alert_dialog_new" :pointer '(:string :string) 1)
                                     (list "%s" message))))
      (unwind-protect
           (progn
             (when detail (gtk-call "gtk_alert_dialog_set_detail" :void '(:pointer :string) dialog detail))
             ;; The buttons are a NULL terminated array of strings, which g_strsplit makes
             (let ((strv (gtk-call "g_strsplit" :pointer '(:string :string :int)
                                   (format nil "~{~a~^~%~}" (mapcar (lambda (b) (substitute #\Space #\Newline b)) buttons))
                                   (string #\Newline) -1)))
               (gtk-call "gtk_alert_dialog_set_buttons" :void '(:pointer :pointer) dialog strv)
               (gtk-call "g_strfreev" :void '(:pointer) strv))
             (gtk-call "gtk_alert_dialog_set_default_button" :void '(:pointer :int) dialog
                       (or (index default) (1- (length buttons))))
             (gtk-call "gtk_alert_dialog_set_cancel_button" :void '(:pointer :int) dialog (or (index cancel) -1))
             (let ((i (run-dialog dialog "gtk_alert_dialog_choose" "gtk_alert_dialog_choose_finish" :int parent)))
               (if (< -1 i (length buttons)) (nth i buttons) cancel)))
        (gtk-call "g_object_unref" :void '(:pointer) dialog)))))

(defun show-message (message &key detail (parent (default-dialog-parent)))
  "Show MESSAGE, and DETAIL below it, with an OK button, and wait until it is closed."
  (ask-question message :detail detail :buttons '("OK") :cancel "OK" :parent parent)
  nil)

;;; Colours and fonts

(defun color-string (color)
  "COLOR, a CSS colour string or a list (red green blue [alpha]) from 0 to 1, as a string
gdk_rgba_parse understands."
  (if (stringp color)
      color
      (destructuring-bind (r g b &optional (a 1)) color
        (format nil "rgba(~d,~d,~d,~a)" (round (* 255 r)) (round (* 255 g)) (round (* 255 b)) (format-real a)))))

(defun parse-color-string (string)
  "The (red green blue alpha) of \"rgb(r,g,b)\" or \"rgba(r,g,b,a)\", from 0 to 1."
  (let* ((numbers (subseq string (1+ (position #\( string)) (position #\) string)))
         (values (mapcar (lambda (s) (parse-number-reply (string-trim " " s) "gdk_rgba_to_string"))
                         (uiop:split-string numbers :separator ","))))
    (destructuring-bind (r g b &optional (a 1)) values
      (list (/ r 255d0) (/ g 255d0) (/ b 255d0) (coerce a 'double-float)))))

(defun choose-color (&key initial title alpha (parent (default-dialog-parent)))
  "Let the user choose a colour, and return it as (red green blue alpha), each from 0 to 1,
or NIL if the dialog was cancelled. INITIAL is a colour to start with, as a CSS string
like \"#3366cc\" or a list like the result. With ALPHA true, the user can choose the
opacity too."
  (with-dialog (dialog "gtk_color_dialog_new")
    (when title (gtk-call "gtk_color_dialog_set_title" :void '(:pointer :string) dialog title))
    (gtk-call "gtk_color_dialog_set_with_alpha" :void '(:pointer :bool) dialog alpha)
    ;; A GdkRGBA is four floats
    (let ((rgba (and initial (gtk-call "g_malloc0" :pointer '(:long) 16))))
      (unwind-protect
           (progn
             (when (and rgba (not (gtk-call "gdk_rgba_parse" :bool '(:pointer :string) rgba (color-string initial))))
               (error "~s is not a colour." initial))
             (let ((chosen (run-dialog dialog "gtk_color_dialog_choose_rgba" "gtk_color_dialog_choose_rgba_finish"
                                       :pointer parent rgba)))
               (when chosen
                 (prog1 (parse-color-string (take-string (gtk-call "gdk_rgba_to_string" :pointer '(:pointer) chosen)))
                   (gtk-call "gdk_rgba_free" :void '(:pointer) chosen)))))
        (when rgba (gtk-call "g_free" :void '(:pointer) rgba))))))

(defun choose-font (&key initial title (parent (default-dialog-parent)))
  "Let the user choose a font, and return its description, like \"Sans Bold 12\" (which
CSS and Pango understand), or NIL if the dialog was cancelled. INITIAL is a description
to start with."
  (with-dialog (dialog "gtk_font_dialog_new")
    (when title (gtk-call "gtk_font_dialog_set_title" :void '(:pointer :string) dialog title))
    (let ((description (and initial (gtk-call "pango_font_description_from_string" :pointer '(:string) initial))))
      (unwind-protect
           (let ((chosen (run-dialog dialog "gtk_font_dialog_choose_font" "gtk_font_dialog_choose_font_finish"
                                     :pointer parent description)))
             (when chosen
               (prog1 (take-string (gtk-call "pango_font_description_to_string" :pointer '(:pointer) chosen))
                 (gtk-call "pango_font_description_free" :void '(:pointer) chosen))))
        (when description (gtk-call "pango_font_description_free" :void '(:pointer) description))))))

(defun font-css (description)
  "CSS declarations for the font DESCRIPTION, like \"Sans Bold 12\" from CHOOSE-FONT:
\"font-family: \\\"Sans\\\"; font-size: 12pt; font-weight: 700; font-style: normal;\".
GTK styles widgets with CSS, which does not take Pango's descriptions."
  (let ((d (gtk-call "pango_font_description_from_string" :pointer '(:string) description)))
    (unwind-protect
         (let ((family (gtk-call "pango_font_description_get_family" :string '(:pointer) d))
               (size (gtk-call "pango_font_description_get_size" :int '(:pointer) d))
               (absolute (gtk-call "pango_font_description_get_size_is_absolute" :bool '(:pointer) d)))
           (format nil "~@[font-family: ~a; ~]~:[~*~;font-size: ~a; ~]font-weight: ~d; font-style: ~a;"
                   (and (plusp (length family)) (quote-string family))
                   (plusp size)
                   ;; Pango sizes are in 1024ths of a point, or of a pixel when absolute
                   (format nil "~a~:[pt~;px~]" (/ (round size 1024/10) 10.0) absolute)
                   (gtk-call "pango_font_description_get_weight" :int '(:pointer) d)
                   (nth (gtk-call "pango_font_description_get_style" :int '(:pointer) d) '("normal" "oblique" "italic"))))
      (gtk-call "pango_font_description_free" :void '(:pointer) d))))
