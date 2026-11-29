;;;; Appearance: CSS style sheets and the application icon.
;;;;
;;;;   (load-css ".warning-text { color: #c01c28; }")
;;;;   (label :label "Careful" :css-class "warning-text")
;;;;
;;;; GTK's own theme has classes too, for example title-1 to title-4, heading, dim-label,
;;;; monospace, suggested-action, destructive-action, error, warning and success.

(in-package #:cl-ez-gtk-server)

(defparameter *default-css* "
.big { font-size: 140%; }
.small { font-size: 85%; }
.bold { font-weight: bold; }
.italic { font-style: italic; }
"
  "The toolkit's style sheet, loaded when GTK-server starts. Its classes can be given to
any widget with :CSS-CLASS.")

(defparameter +css-priorities+
  '((:fallback . 1) (:theme . 200) (:settings . 400) (:application . 600) (:user . 800))
  "GTK's style provider priorities: a rule from a provider of higher priority wins.")

(defun load-css (css &key (priority :application))
  "Use the CSS rules in CSS, a string or the pathname of a .css file, for all windows.
Returns the style provider, for UNLOAD-CSS. PRIORITY is one of :FALLBACK, :THEME,
:SETTINGS, :APPLICATION (the default) and :USER, or GTK's number."
  (let ((priority (if (integerp priority)
                      priority
                      (or (cdr (assoc priority +css-priorities+))
                          (error "~s is not a style priority. Valid are: ~{~s~^ ~}"
                                 priority (mapcar #'car +css-priorities+))))))
    (with-gui ()
      (let ((provider (find-object (gtk-call "gtk_css_provider_new" :pointer '()))))
        (if (pathnamep css)
            (gtk-call "gtk_css_provider_load_from_path" :void '(:widget :string)
                      provider (uiop:native-namestring css))
            (gtk-call "gtk_css_provider_load_from_string" :void '(:widget :string) provider css))
        ;; Rules under @media (prefers-color-scheme: dark) follow GTK's light or dark setting
        ;; (GTK 4.20 and later; the setting follows macOS with the :MACOS look)
        (when (gtk-call "g_object_class_find_property" :pointer '(:pointer :string)
                        (gtk-call "g_type_class_peek" :pointer '(:long) (gtk-call "gtk_css_provider_get_type" :long '()))
                        "prefers-color-scheme")
          (gtk-call "g_object_bind_property" :pointer '(:pointer :string :widget :string :int)
                    (gtk-call "gtk_settings_get_default" :pointer '()) "gtk-interface-color-scheme"
                    provider "prefers-color-scheme" 2))   ; G_BINDING_SYNC_CREATE
        (gtk-call "gtk_style_context_add_provider_for_display" :void '(:pointer :widget :int)
                  (gtk-call "gdk_display_get_default" :pointer '()) provider priority)
        ;; Labels shown already would not show new text decorations (see RELAYOUT-LABEL)
        (with-batch ()
          (loop for object being the hash-values of (connection-objects *connection*)
                when (and (typep object 'label) (gtk-object-handle object))
                  do (relayout-label object)))
        provider))))

(defun unload-css (provider)
  "Stop using the rules of PROVIDER, which LOAD-CSS returned."
  (with-gui ((object-connection provider))
    (gtk-call "gtk_style_context_remove_provider_for_display" :void '(:pointer :widget)
              (gtk-call "gdk_display_get_default" :pointer '()) provider)
    (gtk-call "g_object_unref" :void '(:widget) provider)
    (forget-object provider))
  nil)

(defun set-application-icon (file)
  "Show the image FILE (PNG, JPEG, ICNS, ...) as the application's icon in the macOS Dock.
Call it after the first window was created. Returns true if the icon was set. Elsewhere
than on macOS it does nothing. It needs gtk-server-jetmonk: other GTK-servers do not know
gtk_server_macos_icon and stop with an error."
  (and (uiop:os-macosx-p)
       (equal (raw-gtk "gtk_server_macos_icon" (uiop:native-namestring file)) "1")))

;;; CSS classes of a widget

(defun relayout-label (widget)
  ;; GTK 4.22 does not redraw a label's text decoration (line-through, underline) when
  ;; its CSS classes change, only when its text does: set the text again. Both calls run
  ;; before GTK draws, so the text does not flicker.
  (when (typep widget 'label)
    (with-gui ((object-connection widget))
      (let ((text (label widget)))
        (setf (label widget) "")
        (setf (label widget) text)))))

(defun add-css-class (widget css-class)
  "Give WIDGET the CSS class CSS-CLASS, a string, so that rules for it apply."
  (gtk-call "gtk_widget_add_css_class" :void '(:widget :string) widget css-class)
  (relayout-label widget)
  widget)

(defun remove-css-class (widget css-class)
  "Take the CSS class CSS-CLASS from WIDGET."
  (gtk-call "gtk_widget_remove_css_class" :void '(:widget :string) widget css-class)
  (relayout-label widget)
  widget)

(defun css-class-p (widget css-class)
  "True if WIDGET has the CSS class CSS-CLASS."
  (gtk-call "gtk_widget_has_css_class" :bool '(:widget :string) widget css-class))

;;; Looks

(defparameter *macos-css* "
/* macOS colours and shapes, over GTK's own theme. Light and dark follow the system. */
:root {
  --macos-accent: #007aff;
  --macos-control: #ffffff;
  --macos-control-pressed: #e5e5e5;
  --macos-control-border: rgba(0, 0, 0, 0.18);
  --macos-field: #ffffff;
  --macos-field-border: rgba(0, 0, 0, 0.22);
  --macos-focus: rgba(0, 122, 255, 0.45);
  --macos-window: #ececec;
  --macos-text: rgba(0, 0, 0, 0.85);
}
@media (prefers-color-scheme: dark) {
  :root {
    --macos-accent: #0a84ff;
    --macos-control: #656565;
    --macos-control-pressed: #7a7a7a;
    --macos-control-border: rgba(255, 255, 255, 0.10);
    --macos-field: #1e1e1e;
    --macos-field-border: rgba(255, 255, 255, 0.18);
    --macos-focus: rgba(10, 132, 255, 0.55);
    --macos-window: #323232;
    --macos-text: rgba(255, 255, 255, 0.88);
  }
}

window.background { background-color: var(--macos-window); color: var(--macos-text); }

/* Push buttons: white, slightly rounded, a thin border and shadow */
button {
  min-height: 20px; padding: 2px 12px; border-radius: 6px;
  background-image: none; background-color: var(--macos-control); color: var(--macos-text);
  border: 1px solid var(--macos-control-border);
  box-shadow: 0 1px 1px rgba(0, 0, 0, 0.10);
}
button:active, button:checked { background-color: var(--macos-control-pressed); }
button.suggested-action, button.default {
  background-color: var(--macos-accent); color: white; border-color: transparent;
}
button.flat, button.image-button.flat, headerbar button, menubutton.flat > button,
popover button, list button.flat {
  background-color: transparent; border-color: transparent; box-shadow: none;
}
columnview > header > button {
  border-radius: 0; border: none; border-right: 1px solid var(--macos-control-border);
  box-shadow: none; background-color: transparent; padding: 2px 8px;
}
calendar > header > button {
  background-color: transparent; border-color: transparent; box-shadow: none; padding: 2px 6px;
}
headerbar button:hover, button.flat:hover, calendar > header > button:hover {
  background-color: var(--macos-control-border);
}

/* Text fields */
entry, spinbutton, searchbar entry {
  min-height: 22px; border-radius: 5px; background-color: var(--macos-field);
  border: 1px solid var(--macos-field-border); box-shadow: none;
}
entry:focus-within, spinbutton:focus-within {
  outline: 3px solid var(--macos-focus); outline-offset: -1px;
}
textview text { background-color: var(--macos-field); }

/* Accent: check boxes, radio buttons, switches, sliders, progress, selection */
check:checked, radio:checked, check:indeterminate {
  background-image: none; background-color: var(--macos-accent); color: white; border-color: transparent;
}
switch:checked { background-color: var(--macos-accent); }
scale highlight, progressbar > trough > progress, levelbar block.filled {
  background-color: var(--macos-accent); border-color: transparent;
}
row:selected, listview > row:selected, columnview row:selected, text selection, label selection,
calendar > grid > label.day-number:selected {
  background-color: var(--macos-accent); color: white;
}

/* Tabs: a segmented control on top */
notebook > header { background: none; border: none; }
notebook > header tab { min-height: 20px; padding: 2px 12px; border-radius: 6px; }
notebook > header tab:checked { background-color: var(--macos-control); box-shadow: 0 1px 1px rgba(0, 0, 0, 0.12); }

/* Header bars: macOS title bar height */
headerbar { min-height: 38px; }
"
  "The style sheet of the :MACOS look (see START-GTK-SERVER). Loaded at :SETTINGS
priority: over GTK's theme, under the application's own LOAD-CSS.")

(defun apply-look (look connection)
  "Set CONNECTION up for LOOK, :MACOS or :GTK."
  (check-type look (member :macos :gtk))
  (setf (connection-look connection) look)
  (when (eq look :macos)
    (with-gui (connection)
      ;; macOS's system font at its size; GTK's default there is the same font at 12px
      (call-gtk-function (cached-gtk-function "g_object_set" :void '(:pointer :string :string :null) 2)
                         (list (gtk-call "gtk_settings_get_default" :pointer '()) "gtk-font-name" ".AppleSystemUIFont 13px"))
      ;; Light or dark, now and when the system changes; a GTK-server from before this
      ;; command (gtk-server-jetmonk fc69f25, October 2026) answers -1, unknown
      (when (equal (call-gtk "gtk_server_macos_appearance 1" connection) "-1")
        (warn 'gtk-server-feature-missing
              :command "gtk_server_macos_appearance"
              :consequence "windows do not follow macOS's light or dark appearance"))
      (load-css *macos-css* :priority :settings))))

(defmethod apply-toolkit-initargs :after ((bar header-bar) initargs)
  ;; macOS's own close, minimize and zoom buttons, unless :USE-NATIVE-CONTROLS was given
  (when (and (eq (connection-look (object-connection bar)) :macos)
             (not (member :use-native-controls initargs)))
    (setf (use-native-controls bar) t)))

;;; Pictures of widgets

(defun save-widget-image (widget file &key scale)
  "Save a picture of WIDGET, as GTK draws it now, as the PNG FILE. WIDGET must be shown.
SCALE is pixels per point; by default that of the screen, so 2 on a Retina display."
  (with-gui ((object-connection widget))
    (let* ((width (gtk-call "gtk_widget_get_width" :int '(:widget) widget))
           (height (gtk-call "gtk_widget_get_height" :int '(:widget) widget))
           (scale (or scale (gtk-call "gtk_widget_get_scale_factor" :int '(:widget) widget)))
           (paintable (gtk-call "gtk_widget_paintable_new" :pointer '(:widget) widget))
           (snapshot (gtk-call "gtk_snapshot_new" :pointer '())))
      (when (or (zerop width) (zerop height))
        (error "~s is not shown, so it has no picture." widget))
      (gtk-call "gtk_snapshot_scale" :void '(:pointer :float :float) snapshot scale scale)
      (gtk-call "gdk_paintable_snapshot" :void '(:pointer :pointer :double :double) paintable snapshot width height)
      (let ((node (gtk-call "gtk_snapshot_free_to_node" :pointer '(:pointer) snapshot)))
        (unwind-protect
             (let ((texture (gtk-call "gsk_renderer_render_texture" :pointer '(:pointer :pointer :null)
                                      (gtk-call "gtk_native_get_renderer" :pointer '(:pointer)
                                                (gtk-call "gtk_widget_get_native" :pointer '(:widget) widget))
                                      node)))
               (unwind-protect
                    (unless (gtk-call "gdk_texture_save_to_png" :bool '(:pointer :string) texture
                                      (uiop:native-namestring (merge-pathnames file)))
                      (error "Cannot write ~a." file))
                 (gtk-call "g_object_unref" :void '(:pointer) texture)))
          (when node (gtk-call "gsk_render_node_unref" :void '(:pointer) node))
          (gtk-call "g_object_unref" :void '(:pointer) paintable))))
    file))
