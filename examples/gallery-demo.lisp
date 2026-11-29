;;;; A gallery of the smaller widgets: a header bar, notebook tabs, a paned view, an
;;;; expander, a calendar, search and password entries, an image, a spinner, a level bar
;;;; and a link.
;;;;
;;;;   (asdf:load-system "cl-ez-gtk-server")
;;;;   (load "examples/gallery-demo.lisp")
;;;;   (ezgtk-gallery:gallery)

(defpackage #:ezgtk-gallery
  (:use #:cl #:ezgtk)
  (:export #:gallery))

(in-package #:ezgtk-gallery)

(defparameter *fruits* '("Apple" "Apricot" "Banana" "Blueberry" "Cherry" "Grape" "Kiwi"
                         "Lemon" "Mango" "Orange" "Peach" "Pear" "Plum" "Raspberry"))

(define-window gallery-window ()
  ()
  (:default-size 560 420)
  (:header-bar
    (header-bar
      (button :label "Busy" :pack :start :on-click 'toggle-busy)
      (spinner :name busy :pack :start)
      (menu-button :icon-name "open-menu-symbolic" :pack :end
                   :menu '(("Go to" ("Inputs" go-to :radio 0 :checked t)
                                    ("Layout" go-to :radio 1)
                                    ("Feedback" go-to :radio 2))
                           :separator
                           ("About" about)))
      (label :label "Gallery" :css-class "heading" :pack :title)))
  (:layout
    (notebook :name tabs :on-change 'tab-changed
      (column :tab "Inputs"
        (search-entry :name finder :placeholder-text "Search fruit" :on-change 'search-fruit)
        (label :name matches :halign :start :wrap t)
        (row (label :label "Password:") (password-entry :name secret :show-peek-icon t :hexpand t
                                                        :on-activate 'check-password))
        (calendar :name cal :on-change 'day-chosen :halign :start)
        (label :name chosen-day :halign :start :css-class "dim-label"))
      (paned :tab "Layout" :paned-position 180
        (column (label :label "Drag the handle →" :css-class "dim-label")
                (image :icon-name "folder" :pixel-size 64))
        (column (expander :label "Details" :expanded t
                  (label :label "An expander shows or hides what is inside it." :wrap t :xalign 0))
                (expander :label "More details"
                  (label :label "Paned views split a window in two; the user moves the handle." :wrap t :xalign 0))))
      (column :tab "Feedback"
        (label :label "A level bar:" :halign :start)
        (level-bar :name level :min-value 0 :max-value 10 :value 3)
        (scale :name level-scale :minimum 0 :maximum 10 :value 3 :draw-value t :on-change 'level-changed)
        (link-button :uri "https://www.gtk.org" :label "The GTK website" :halign :start)))))

(defmethod initialize-instance :after ((w gallery-window) &key)
  (search-fruit w nil)
  (day-chosen w (cal w)))

(define-handler toggle-busy ((w gallery-window))
  (setf (spinning (busy w)) (not (spinning (busy w)))))

(define-handler go-to ((w gallery-window) menu &key state)
  (setf (page (tabs w)) state))

(define-handler tab-changed ((w gallery-window) tabs)
  ;; Keep the menu's radio items in step when a tab is clicked
  (let ((menu (find-if (lambda (c) (typep c 'menu-button)) (children (title-widget-bar w)))))
    (when (and menu (not (eql (action-state menu 'go-to) (page tabs))))
      (setf (action-state menu 'go-to) (page tabs)))))

(defun title-widget-bar (w)
  (find-if (lambda (c) (typep c 'header-bar)) (children w)))

(define-handler about ((w gallery-window))
  (show-message "Gallery" :detail "The smaller widgets of cl-ez-gtk-server."))

(define-handler search-fruit ((w gallery-window))
  (let* ((text (string-downcase (text (finder w))))
         (found (remove-if-not (lambda (f) (search text (string-downcase f))) *fruits*)))
    (setf (label (matches w)) (format nil "~:[No fruit matches.~;~:*~{~a~^, ~}~]" found))))

(define-handler check-password ((w gallery-window) entry)
  (show-message (if (string= (text entry) "swordfish") "Correct." "Wrong password.")
                :detail "The password is swordfish."))

(define-handler day-chosen ((w gallery-window) calendar)
  (destructuring-bind (year month day) (date calendar)
    (setf (label (chosen-day w)) (format nil "Chosen: ~d-~2,'0d-~2,'0d" year month day))))

(define-handler level-changed ((w gallery-window) scale)
  (setf (value (level w)) (value scale)))

(defun gallery ()
  "Open the gallery."
  (unless (and *connection* (connection-alive-p *connection*))
    (start-gtk-server))
  (open-window 'gallery-window))
