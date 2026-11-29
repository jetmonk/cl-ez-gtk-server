;;;; cl-ez-gtk-server: a CLOS toolkit for GTK4 user interfaces through GTK-server.

(defsystem "cl-ez-gtk-server"
  :description "A small Common Lisp toolkit for GTK4 user interfaces through GTK-server"
  :author "JTK"
  :license "MIT"
  :version "0.1.0"
  :depends-on ("uiop" "bordeaux-threads")
  :serial t
  :components ((:module "src"
                :serial t
                :components ((:file "package")
                             (:file "conditions")
                             (:file "types")
                             (:file "connection")
                             (:file "functions")
                             (:file "enums")
                             (:file "objects")
                             (:file "generated/gtk-classes")
                             (:file "containers")
                             (:file "events")
                             (:file "layout")
                             (:file "widgets")
                             (:file "lists")
                             (:file "tables")
                             (:file "dialogs")
                             (:file "menus")
                             (:file "style"))))
  :in-order-to ((test-op (test-op "cl-ez-gtk-server/tests"))))

(defsystem "cl-ez-gtk-server/generator"
  :description "Development tool: writes src/generated/gtk-classes.lisp from GTK's Gtk-4.0.gir"
  :depends-on ("cl-ez-gtk-server" "xmls")
  :components ((:module "tools" :components ((:file "generator")))))

(defsystem "cl-ez-gtk-server/tests"
  :description "Tests for cl-ez-gtk-server; they start a real GTK-server"
  :depends-on ("cl-ez-gtk-server")
  :serial t
  :components ((:module "tests"
                :serial t
                :components ((:file "harness")
                             (:file "connection-tests")
                             (:file "generator-tests")
                             (:file "object-tests")
                             (:file "event-tests")
                             (:file "layout-tests")
                             (:file "widget-tests")
                             (:file "batch-tests")
                             (:file "list-tests")
                             (:file "table-tests")
                             (:file "dialog-tests")
                             (:file "menu-tests")
                             (:file "more-widget-tests"))))
  :perform (test-op (op c) (uiop:symbol-call :cl-ez-gtk-server/tests :run-tests)))

(defsystem "cl-ez-gtk-server/canvas"
  :description "A canvas widget drawn from Lisp with Cairo, through a memory mapped buffer"
  :depends-on ("cl-ez-gtk-server" "cffi" "cl-cairo2")
  :components ((:module "canvas" :components ((:file "canvas"))))
  :in-order-to ((test-op (test-op "cl-ez-gtk-server/canvas-tests"))))

(defsystem "cl-ez-gtk-server/canvas-tests"
  :description "Tests for the canvas, with all the core tests"
  :depends-on ("cl-ez-gtk-server/tests" "cl-ez-gtk-server/canvas")
  :components ((:module "tests" :components ((:file "canvas-tests"))))
  :perform (test-op (op c) (uiop:symbol-call :cl-ez-gtk-server/tests :run-tests)))
