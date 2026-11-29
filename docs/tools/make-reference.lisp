;;;; Write the reference chapters of the manual from the toolkit itself.
;;;;
;;;;   sbcl --non-interactive --load docs/tools/make-reference.lisp
;;;;
;;;; docs/src/10-widgets.md: every widget class, with a picture, its toolkit accessors,
;;;; events and GTK properties. Property descriptions are the first sentence of GTK's
;;;; own documentation, from the .gir files the class generator reads.
;;;; docs/src/11-functions.md: the other exported functions, macros, variables and
;;;; conditions, with their docstrings, grouped by source file.
;;;; Pictures go to docs/images/ref-*.png. Development tool: needs SBCL (sb-introspect),
;;;; xmls for the generator, and a GTK-server for the pictures.

(require :asdf)
(require :sb-introspect)
(defvar *docs* (merge-pathnames "../" (make-pathname :name nil :type nil :defaults *load-truename*)))
(push (merge-pathnames "../" *docs*) asdf:*central-registry*)
(asdf:load-system "cl-ez-gtk-server/canvas" :verbose nil)
(asdf:load-system "cl-ez-gtk-server/generator" :verbose nil)

(defpackage #:make-reference
  (:use #:cl)
  (:local-nicknames (#:ez #:cl-ez-gtk-server) (#:gen #:cl-ez-gtk-server/generator)))
(in-package #:make-reference)

(defvar *docs* cl-user::*docs*)

;;; The classes, in groups, with a sentence each and an example for the picture

(defparameter *groups*
  '(("Windows and containers"
     (window "A top-level window. It holds one child, and optionally a header bar as its title bar."
      nil)
     (box "Arranges its children in a row or a column."
      (box :spacing 6 "One" "Two" "Three"))
     (grid "Arranges its children in rows and columns; children take :column, :row, :width and :height."
      (grid :column-spacing 12 :row-spacing 6
            (label :label "Name" :column 0 :row 0) (entry :column 1 :row 0)
            (label :label "Email" :column 0 :row 1) (entry :column 1 :row 1)))
     (scrolled "Shows part of its one child, with scroll bars."
      (scrolled :min-content-width 220 :min-content-height 90
                (label :label "A long text in a scrolled window, which shows part of it. The rest is reached by scrolling."
                       :wrap t :xalign 0)))
     (frame "Draws a frame around its one child, with an optional label."
      (frame :label "Frame" (label :label "Contents" :margin 12)))
     (paned "Two children side by side, or one above the other, with a handle between them that the user drags."
      (paned :paned-position 110 :height-request 70
             (label :label "Start") (label :label "End")))
     (notebook "Pages with tabs; each child is a page, with its tab text given as :tab."
      (notebook (label :label "First page" :margin 12 :tab "First")
                (label :label "Second page" :margin 12 :tab "Second")))
     (expander "Shows or hides its one child when its title is clicked."
      (expander :label "Details" :expanded t (label :label "The child of the expander")))
     (header-bar "A title bar for a window, with widgets at its start and end; give it as (:header-bar ...) in define-window."
      (header-bar :width-request 300 (button :label "Open" :pack :start)
                  (label :label "Title" :pack :title)
                  (menu-button :icon-name "open-menu-symbolic" :pack :end))))
    ("Controls"
     (button "A push button."
      (button :label "Button"))
     (toggle-button "A button that stays pressed until clicked again."
      (toggle-button :label "Toggle" :active t))
     (check "A check box."
      (box :orientation :vertical (check :label "Check" :active t) (check :label "Not checked")))
     (switch "An on/off switch."
      (switch :active t :halign :start))
     (link-button "A button that opens a web address."
      (link-button :uri "https://www.gtk.org" :label "www.gtk.org"))
     (menu-button "A button that shows a menu."
      (menu-button :label "Menu" :menu (("Open" ignore) ("Save" ignore))))
     (scale "A slider for a number between a minimum and a maximum."
      (scale :minimum 0 :maximum 10 :value 4 :draw-value t :width-request 220))
     (spin "An entry for a number, with buttons to change it."
      (spin :minimum 0 :maximum 100 :value 42))
     (drop-down "A button that shows a list of choices."
      (drop-down :items ("Red" "Green" "Blue") :selected 1))
     (calendar "A month calendar, from which the user chooses a day."
      (calendar :date (2026 1 15))))
    ("Text"
     (label "Text that the user reads but does not edit."
      (label :label "A label"))
     (entry "A one-line text field."
      (entry :text "Some text" :width-request 220))
     (search-entry "A text field for searching, which reports changes after a short pause."
      (search-entry :text "query" :width-request 220))
     (password-entry "A text field that hides what is typed."
      (password-entry :text "secret" :show-peek-icon t :width-request 220))
     (text-view "A text field of several lines."
      (scrolled :min-content-width 220 :min-content-height 70
                (text-view :text "Several lines
of text." :wrap-mode :word))))
    ("Lists and tables"
     (list-view "A long list of strings, which GTK fills only as far as it is visible."
      (scrolled :min-content-width 200 :min-content-height 90
                (list-view :items ("Apple" "Banana" "Cherry" "Date") :selected 1)))
     (list-box "A list whose rows are ordinary widgets, for up to a few hundred rows."
      (list-box :width-request 200 (row (check :active t) "First row")
                (row (check) "Second row")))
     (column-view "A table of rows and sortable columns."
      (scrolled :min-content-width 260 :min-content-height 100
                (column-view :columns (("Name" :expand t) ("Size" :kind :number) ("Done" :kind :check))
                             :rows (("notes.txt" 1200 t) ("photo.jpg" 340000 nil))))))
    ("Display"
     (image "An icon, or a small image from a file."
      (image :icon-name "folder" :pixel-size 48))
     (picture "An image from a file, shown at a size that fits."
      nil)
     (progress "A bar that shows how far an operation is."
      (progress :fraction 0.6 :width-request 220))
     (level-bar "A bar that shows a level, like a battery charge."
      (level-bar :min-value 0 :max-value 10 :value 7 :width-request 220))
     (spinner "An animation that shows that something is going on."
      (spinner :spinning t))
     (separator "A line between widgets."
      (box :orientation :vertical :spacing 6 "Above" (separator) "Below")))
    ("Menus"
     (menu-bar "A menu bar; its menus are given as :menu, see the menu function."
      (menu-bar :width-request 240 :menu (("File" ("Open" ignore)) ("Edit" ("Copy" ignore)) ("Help" ("About" ignore))))))
    ("Base classes"
     (widget "The base class of all widgets. Its properties, like margins and alignment, apply to every widget."
      nil)
     (range "The base class of scale and spin, with a value between a minimum and a maximum."
      nil)
     (list-base "The base class of list-view."
      nil)))
  "Groups of classes: (title (class description example) ...). The example is a layout
form for the picture, or NIL for none.")

;;; GTK's documentation

(gen::load-gir "Gtk" "4.0")

(defun gir-node (qualified)
  (cdr (gethash qualified gen::*types*)))

(defun node-doc (node)
  (let ((doc (first (gen::child-nodes node "doc"))))
    (and doc (apply #'concatenate 'string (remove-if-not #'stringp (xmls:node-children doc))))))

(defun property-doc (qualified name)
  "GTK's documentation of the property NAME, looked up in QUALIFIED (like \"Gtk.Button\"),
its interfaces and its ancestors."
  (let ((node (gir-node qualified)))
    (when node
      (or (let ((p (find name (gen::child-nodes node "property")
                         :key (lambda (p) (gen::attr p "name")) :test #'equal)))
            (and p (node-doc p)))
          (loop for i in (gen::child-nodes node "implements")
                thereis (property-doc (gen::qualify (gen::attr i "name") "Gtk") name))
          (let ((parent (gen::attr node "parent")))
            (and parent (property-doc (gen::qualify parent "Gtk") name)))))))

(defun replace-all (string old new)
  (with-output-to-string (out)
    (loop with start = 0
          for i = (search old string :start2 start)
          do (write-string string out :start start :end (or i (length string)))
          while i
          do (write-string new out)
             (setf start (+ i (length old))))))

(defun clean-links (text)
  "TEXT with GTK's [kind@Namespace.Name:detail] links and %TRUE-style constants made plain."
  (let ((out (make-string-output-stream)) (i 0))
    (loop
      (let ((open (position #\[ text :start i)))
        (unless open (write-string text out :start i) (return))
        (let ((close (position #\] text :start open))
              (at (position #\@ text :start open)))
          (cond ((and close at (< at close))
                 (write-string text out :start i :end open)
                 (let* ((target (subseq text (1+ at) close))
                        (colon (position #\: target)))
                   (format out "`~a`"
                           (cond (colon (subseq target (1+ colon)))
                                 ((member (subseq text (1+ open) at) '("class" "iface" "enum" "flags" "struct" "type")
                                          :test #'equal)
                                  (remove #\. target))
                                 (t (subseq target (1+ (or (position #\. target) -1)))))))
                 (setf i (1+ close)))
                (t (write-string text out :start i :end (1+ open))
                   (setf i (1+ open)))))))
    (let ((s (get-output-stream-string out)))
      (dolist (pair '(("%TRUE" . "true") ("%FALSE" . "false") ("%NULL" . "NIL") ("#Gtk" . "Gtk")))
        (setf s (replace-all s (car pair) (cdr pair))))
      s)))

(defun first-sentence (text)
  "The first sentence of TEXT's first paragraph, on one line, for a table cell."
  (when text
    (let* ((paragraph (subseq text 0 (or (search (format nil "~%~%") text) (length text))))
           (line (substitute #\Space #\Newline (clean-links paragraph)))
           (end (loop for i from 0 below (1- (length line))
                      when (and (char= (char line i) #\.) (char= (char line (1+ i)) #\Space)
                                (not (and (> i 2) (string= (subseq line (- i 3) i) " e.g"))))
                        return (1+ i))))
      (replace-all (string-trim " " (subseq line 0 (or end (length line)))) "|" "\\|"))))

;;; What the toolkit knows

(defun class-info (class) (ez::find-class-info class))

(defun qualified-gtk-name (info)
  (let ((name (ez::class-info-gtk-type info)))
    (format nil "Gtk.~a" (subseq name 3))))

(defun property-accessor-p (symbol)
  (loop for info being the hash-values of ez::*class-infos*
        thereis (find symbol (ez::class-info-properties info) :key #'ez::property-spec-lisp-name)))

(defun class-of-gtk-type (gtk-type)
  (loop for info being the hash-values of ez::*class-infos*
        when (equal (ez::class-info-gtk-type info) gtk-type) return (ez::class-info-name info)))

(defun type-text (spec)
  "How SPEC's values are written in Lisp."
  (let ((enum (ez::property-spec-enum spec)))
    (format nil "~a~:[~; (read-only)~]~:[~; (initarg only)~]"
            (cond (enum
                   (let ((keys (ez:enum-keywords enum))
                         (flags (eq (ez::gtk-enum-kind (ez::find-enum enum)) :flags)))
                     (format nil "~:[one of~;a list of~] ~{`~(~s~)`~^, ~}~:[~;, …~]" flags
                             (subseq keys 0 (min 6 (length keys))) (> (length keys) 6))))
                  (t (case (ez::property-spec-type spec)
                       (:bool "boolean")
                       ((:int :long) "integer")
                       ((:double :float) "number")
                       (:string "string")
                       (:widget (let* ((gtk (ez::property-spec-object-type spec))
                                       (lisp (and gtk (class-of-gtk-type gtk))))
                                  (cond (lisp (format nil "a `~(~a~)`" lisp))
                                        (gtk (format nil "a ~a" gtk))
                                        (t "an object"))))
                       (t (string-downcase (ez::property-spec-type spec))))))
            (ez::property-spec-read-only spec)
            (ez::property-spec-construct-only spec))))

(defparameter *event-data*
  '((nil . "") (:position . "`position`") (:row . "`position`, `child`")
    (:column-view-row . "`position`, `row`") (:click . "`x`, `y`, `button`, `modifiers`")
    (:pointer . "`x`, `y`, `modifiers`") (:scroll . "`direction`, `modifiers`")
    (:key . "`key`, `keyval`, `modifiers`"))
  "The event data, as keyword arguments of the handler, for each kind in ezgtk::*events*.")

(defun class-events (class)
  "(initarg generic-function data-kind) for the events CLASS has. The pointer and key
events, which every widget has, only for WIDGET itself."
  (loop for (initarg generic-function entries) in ez::*events*
        for entry = (find-if (lambda (e) (subtypep class (first e))) entries)
        when (and entry (or (eq class 'ez:widget) (not (eq (first entry) 'ez:widget))))
          collect (list initarg generic-function (getf (cddr entry) :data))))

(defun event-function-p (symbol)
  (find symbol ez::*events* :key #'second))

(defun specialized-on-p (gf class position)
  (some (lambda (m) (eq (nth position (sb-mop:method-specializers m)) (find-class class)))
        (sb-mop:generic-function-methods gf)))

(defun class-extras (class)
  "The exported generic functions, other than property accessors and events, with a method
for CLASS itself; each as (symbol setf-p)."
  (let ((extras '()))
    (do-external-symbols (s :ezgtk)
      (when (and (fboundp s) (typep (fdefinition s) 'generic-function)
                 (not (property-accessor-p s)) (not (event-function-p s))
                 (not (member s '(ez:add-child ez:remove-child ez:destroy ez:build-layout ez:object-forgotten))))
        (let ((setf-gf (and (fboundp `(setf ,s)) (fdefinition `(setf ,s)))))
          (when (or (specialized-on-p (fdefinition s) class 0)
                    (and (typep setf-gf 'generic-function) (specialized-on-p setf-gf class 1)))
            (push (list s (and setf-gf t)) extras)))))
    (sort extras #'string< :key (lambda (e) (symbol-name (first e))))))

(defun doc-sentence (symbol kind)
  (let ((doc (documentation symbol kind)))
    (and doc (first-sentence (substitute #\Space #\Newline doc)))))

;;; Pictures

(defun build (form)
  "The widget for a layout FORM, built at run time, and its placement keys."
  (if (stringp form)
      (values (make-instance 'ez:label :label form) '())
      (multiple-value-bind (class initargs placement children) (ez::parse-layout-form form)
        (let ((object (apply #'make-instance class initargs)))
          (dolist (child children)
            (multiple-value-bind (widget child-placement) (build child)
              (apply #'ez:add-child object widget child-placement)))
          (values object placement)))))

(defun picture (class form)
  "Make docs/images/ref-CLASS.png from FORM; returns its file name."
  (let* ((window (make-instance 'ez:window :title (string-downcase class)))
         (box (make-instance 'ez:box :margin 16)))
    (ez:add-child window box)
    (ez:add-child box (build form))
    (setf (ez:visible window) t)
    (sleep 0.7)
    (let ((name (format nil "ref-~(~a~).png" class)))
      (ez:save-widget-image box (merge-pathnames (concatenate 'string "images/" name) *docs*))
      (ez:destroy window)
      name)))

;;; The widgets chapter

(defun write-class (class description example out)
  (let ((info (class-info class)))
    (format out "~%### ~(~a~)~%~%" class)
    (when example
      ;; No caption: a captioned picture becomes a figure, which LaTeX moves elsewhere
      (format out "![](../images/~a)~%~%" (picture class example)))
    (format out "~a~%~%" description)
    (when info
      (format out "GTK class `~a`~@[, a kind of [~(~a~)](#~:*~(~a~))~].~%"
              (ez::class-info-gtk-type info)
              (let ((parent (ez::class-info-parent info))) (and parent (not (eq parent 'ez:gtk-object)) parent))))
    (let ((extras (class-extras class)))
      (when extras
        (format out "~%Toolkit accessors:~%~%")
        (dolist (e extras)
          (format out "- `~(~a~)`~:[~; (with `setf`)~]: ~a~%" (first e) (second e)
                  (or (doc-sentence (first e) 'function) "")))))
    (let ((events (class-events class)))
      (when events
        (format out "~%| Event | Generic function | Event data |~%|---|---|---|~%")
        (dolist (e events)
          (format out "| `~(~s~)` | `~(~a~)` | ~a |~%" (first e) (second e)
                  (cdr (assoc (third e) *event-data*))))))
    (let ((specs (and info (ez::class-info-properties info))))
      (when specs
        (format out "~%| Property | Type | Description |~%|---|---|---|~%")
        (dolist (spec (sort (copy-list specs) #'string< :key (lambda (s) (symbol-name (ez::property-spec-lisp-name s)))))
          (format out "| `~(~a~)` | ~a | ~a |~%" (ez::property-spec-lisp-name spec) (type-text spec)
                  (or (first-sentence (property-doc (qualified-gtk-name info) (ez::property-spec-gtk-name spec))) "")))))))

(defun write-widgets (file)
  (with-open-file (out file :direction :output :if-exists :supersede :external-format :utf-8)
    (format out "# Widget reference

This chapter is generated from the toolkit (`docs/tools/make-reference.lisp`).

Each widget is a class; `make-instance` creates one, and a layout form like
`(button :label \"OK\")` does the same in `define-window`. Every property is an
accessor and, unless it is read-only, an initarg and a `setf`-able place:
`(label b)`, `(setf (label b) \"OK\")`, `(make-instance 'button :label \"OK\")`.
A class also has the properties of the classes it is a kind of; all widgets have
those of `widget`.

Properties whose values come from a fixed set take keywords, like `:center`;
`(enum-keywords 'align)` lists them. An event is given as an initarg with a
function, like `:on-click 'save`, and calls the generic function shown with the
window, the widget and the event data as keyword arguments. The pictures show
the macOS look.
")
    (ez:start-gtk-server :event-loop t)
    (unwind-protect
         (dolist (group *groups*)
           (format out "~%## ~a~%" (first group))
           (dolist (entry (rest group))
             (destructuring-bind (class description example) entry
               (format t "~&  ~(~a~)~%" class)
               (write-class (find-symbol (symbol-name class) :ezgtk) description example out))))
      (ez:stop-gtk-server))))

;;; The functions chapter

(defparameter *files*
  '(("connection" "GTK-server and the connection")
    ("events" "Events and the event loop")
    ("layout" "Windows and layouts")
    ("containers" "Containers")
    ("objects" "Objects and properties")
    ("widgets" "Widget data")
    ("lists" "Lists")
    ("tables" "Tables")
    ("menus" "Menus and shortcuts")
    ("dialogs" "Dialogs")
    ("style" "Appearance")
    ("canvas" "The canvas (system cl-ez-gtk-server/canvas)")
    ("functions" "Calling GTK directly")
    ("enums" "Enumerations"))
  "Source files in the order of the chapter, with their section titles.")

(defun source-file (symbol kind)
  (let ((source (first (sb-introspect:find-definition-sources-by-name symbol kind))))
    (and source (sb-introspect:definition-source-pathname source)
         (pathname-name (sb-introspect:definition-source-pathname source)))))

(defun reader-info (symbol)
  "For a slot accessor: the class of the slot and the slot's documentation, else NIL."
  (let ((f (fdefinition symbol)))
    (when (typep f 'generic-function)
      (let ((m (find-if (lambda (m) (typep m 'sb-mop:standard-reader-method))
                        (sb-mop:generic-function-methods f))))
        (when m
          (values (class-name (first (sb-mop:method-specializers m)))
                  (documentation (sb-mop:accessor-method-slot-definition m) t)))))))

(defun function-file (symbol kind)
  (or (source-file symbol kind)
      (source-file symbol :generic-function)
      (let ((class (reader-info symbol)))
        (and class (source-file class :class)))
      (loop for c in '(ez:gtk-server-died ez:gtk-server-protocol-error ez:gtk-server-error)
            when (eql 0 (search (symbol-name c) (symbol-name symbol))) return "conditions")))

(defun documented-symbols ()
  "(file kind symbol) for the exported functions, macros, variables and conditions."
  (let ((entries '()))
    (do-external-symbols (s :ezgtk)
      (cond ((and (fboundp s) (not (property-accessor-p s)) (not (event-function-p s)))
             (let ((kind (if (macro-function s) :macro :function)))
               (push (list (or (function-file s kind) "other") kind s) entries)))
            ((and (boundp s) (not (constantp s)) (documentation s 'variable))
             (push (list (or (source-file s :variable) "other") :variable s) entries)))
      (when (and (find-class s nil) (subtypep s 'condition))
        (push (list "conditions" :condition s) entries)))
    entries))

(defun lambda-list-text (symbol)
  "SYMBOL's lambda list for the reader: without default values, but with the destructuring
lists of macros; a slot accessor's argument named after its class."
  (let ((*print-case* :downcase) (*package* (find-package :ezgtk)))
    (labels ((text (list)
               (let ((after-keyword nil))
                 (format nil "~{~a~^ ~}"
                         (mapcar (lambda (x)
                                   (cond ((member x lambda-list-keywords) (setf after-keyword t) (format nil "~a" x))
                                         ((and (listp x) after-keyword) (format nil "~a" (first x)))
                                         ((listp x) (format nil "(~a)" (text x)))
                                         (t (format nil "~a" x))))
                                 list)))))
      (let ((class (reader-info symbol)))
        (if class
            (format nil "~a" class)
            (text (sb-introspect:function-lambda-list symbol)))))))

(defun write-entry (kind symbol out)
  (let ((*print-case* :downcase))
    (ecase kind
      ((:function :macro)
       (format out "~%#### `(~(~a~)~@[ ~a~])`~@[ *macro*~]~%~%" symbol
               (let ((l (lambda-list-text symbol))) (and (plusp (length l)) l))
               (eq kind :macro))
       (format out "~a~%" (or (documentation symbol 'function)
                              (multiple-value-bind (class doc) (reader-info symbol)
                                (and class (format nil "~@[~a ~]~:[~;`setf` changes it.~]" doc
                                                   (fboundp `(setf ,symbol)))))
                              "")))
      (:variable
       (format out "~%#### `~(~a~)` *variable*~%~%~a~%" symbol (documentation symbol 'variable)))
      (:condition
       (format out "~%#### `~(~a~)` *condition*~%~%~a~%" symbol (or (documentation symbol 'type) ""))))))

(defun write-functions (file)
  (let ((entries (documented-symbols)))
    (with-open-file (out file :direction :output :if-exists :supersede :external-format :utf-8)
      (format out "# Function reference

This chapter is generated from the docstrings of the toolkit. Property accessors and
the generic functions of events are described with the widgets.

In docstrings, names in capitals are arguments, as is usual in Lisp.
")
      (loop for (name title) in (remove-duplicates (append *files* '(("conditions" "Conditions") ("other" "Other")))
                                                   :key #'first :test #'equal :from-end t)
            for here = (sort (remove-if-not (lambda (e) (equal (first e) name)) entries)
                             #'string< :key (lambda (e) (symbol-name (third e))))
            when here
              do (format out "~%## ~a~%" title)
                 (dolist (e here) (write-entry (second e) (third e) out))))))

;;; Main

(write-widgets (merge-pathnames "src/10-widgets.md" *docs*))
(write-functions (merge-pathnames "src/11-functions.md" *docs*))
(format t "~&Wrote src/10-widgets.md and src/11-functions.md~%")
(sb-ext:exit :code 0 :abort t)
