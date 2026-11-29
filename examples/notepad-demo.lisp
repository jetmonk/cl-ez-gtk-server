;;;; A notepad: open and save text files, choose the font and colour. Uses every dialog,
;;;; and a menu bar with keyboard shortcuts (Command on macOS, Control elsewhere).
;;;;
;;;;   (asdf:load-system "cl-ez-gtk-server")
;;;;   (load "examples/notepad-demo.lisp")
;;;;   (ezgtk-notepad:notepad)

(defpackage #:ezgtk-notepad
  (:use #:cl #:ezgtk)
  (:export #:notepad))

(in-package #:ezgtk-notepad)

(define-window notepad-window ()
  ((file :initform nil :accessor notepad-file)
   (saved-text :initform "" :accessor saved-text)
   (style :initform nil :accessor notepad-style
          :documentation "The style provider with the chosen font and colour.")
   (font :initform nil :accessor notepad-font)
   (colour :initform nil :accessor notepad-colour))
  (:title "Notepad")
  (:default-size 600 450)
  (:layout
    (column :margin 0 :spacing 0
      (menu-bar :menu '(("File" ("New" new-file :shortcut "<Primary>n")
                                ("Open…" open-file :shortcut "<Primary>o")
                                :separator
                                ("Save" save-file :shortcut "<Primary>s")
                                ("Save as…" save-file-as :shortcut "<Shift><Primary>s")
                                :separator
                                ("Close" close-notepad :shortcut "<Primary>w"))
                        ("Format" ("Word wrap" toggle-wrap :toggle t :checked t)
                                  :separator
                                  ("Font…" change-font)
                                  ("Colour…" change-colour))
                        ("Help" ("About" about))))
      (scrolled :expand t :margin 8
        (text-view :name editor :css-class "notepad-text" :wrap-mode :word :monospace t))
      (label :name status :halign :start :css-class "dim-label" :margin 8 :label "New file"))))

;;; Files

(defun unsaved-p (w) (string/= (text (editor w)) (saved-text w)))

(defun discard-ok-p (w)
  "True if there are no unsaved changes, or the user agrees to lose them."
  (or (not (unsaved-p w))
      (equal (ask-question "Discard the unsaved changes?"
                           :detail "The text was changed since it was last saved."
                           :buttons '("Cancel" "Discard") :cancel "Cancel")
             "Discard")))

(defun show-file (w file text)
  (setf (notepad-file w) file
        (text (editor w)) text
        (saved-text w) text
        (title w) (if file (format nil "~a — Notepad" (file-namestring file)) "Notepad")
        (label (status w)) (if file (namestring file) "New file")))

(define-handler new-file ((w notepad-window))
  (when (discard-ok-p w)
    (show-file w nil "")))

(define-handler open-file ((w notepad-window))
  (when (discard-ok-p w)
    (let ((file (choose-file :title "Open a text file"
                             :filters '(("Text files" "*.txt" "*.md" "*.lisp") ("All files" "*")))))
      (when file
        (handler-case (show-file w file (uiop:read-file-string file))
          (error (e) (show-message "The file could not be read." :detail (princ-to-string e))))))))

(defun write-to (w file)
  (handler-case
      (progn (with-open-file (s file :direction :output :if-exists :supersede)
               (write-string (text (editor w)) s))
             (show-file w file (text (editor w))))
    (error (e) (show-message "The file could not be saved." :detail (princ-to-string e)))))

(define-handler save-file-as ((w notepad-window))
  (let ((file (choose-file :mode :save :title "Save the text"
                           :name (if (notepad-file w) (file-namestring (notepad-file w)) "untitled.txt"))))
    (when file (write-to w file))))

(define-handler save-file ((w notepad-window))
  (if (notepad-file w)
      (write-to w (notepad-file w))
      (save-file-as w nil)))

;;; Wrapping, font and colour

(define-handler toggle-wrap ((w notepad-window) menu &key state)
  (setf (wrap-mode (editor w)) (if state :word :none)))

(define-handler close-notepad ((w notepad-window))
  (when (discard-ok-p w)
    (destroy w)))


(defun restyle (w)
  (when (notepad-style w) (unload-css (notepad-style w)))
  (let ((colour (and (notepad-colour w)
                     (destructuring-bind (r g b a) (notepad-colour w)
                       (format nil "color: rgba(~d, ~d, ~d, ~,2f);" (round (* 255 r)) (round (* 255 g)) (round (* 255 b)) a)))))
    (setf (notepad-style w)
          (load-css (format nil ".notepad-text { ~@[~a~] ~@[~a~] }"
                            (and (notepad-font w) (font-css (notepad-font w)))
                            colour)))))

(define-handler change-font ((w notepad-window))
  (let ((font (choose-font :initial (or (notepad-font w) "Monospace 12"))))
    (when font
      (setf (notepad-font w) font
            (label (status w)) (format nil "Font: ~a" font))
      (restyle w))))

(define-handler change-colour ((w notepad-window))
  (let ((colour (choose-color :initial (or (notepad-colour w) "black"))))
    (when colour
      (setf (notepad-colour w) colour)
      (restyle w))))

(define-handler about ((w notepad-window))
  (show-message "Notepad" :detail "An example of cl-ez-gtk-server's dialogs."))

(defun notepad ()
  "Open a notepad."
  (unless (and *connection* (connection-alive-p *connection*))
    (start-gtk-server))
  (open-window 'notepad-window))
