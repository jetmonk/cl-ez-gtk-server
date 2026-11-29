# Function reference

This chapter is generated from the docstrings of the toolkit. Property accessors and
the generic functions of events are described with the widgets.

In docstrings, names in capitals are arguments, as is usual in Lisp.

## GTK-server and the connection

#### `*batch-chunk-bytes*` *variable*

The most command text WITH-BATCH sends before reading the replies. While a chunk is
being written, GTK-server may be writing replies that nobody reads yet; a chunk that fits
in the pipe to GTK-server cannot block, so the two processes can never wait for each
other. Pipes hold at least 4 KB on Linux and 16 KB on macOS.

#### `*connection*` *variable*

The current connection, used by CALL-GTK and all functions built on it.

#### `*debug*` *variable*

When true, print every command and reply on *TRACE-OUTPUT*.

#### `*gtk-server-program*` *variable*

The GTK-server program: a name to find on the PATH, or a full path.

#### `(call-gtk command &optional connection)`

Send COMMAND, a complete command line, to GTK-server and return its reply as a string.

#### `(connection-alive-p connection)`

`setf` changes it.

#### `(connection-look connection)`

:MACOS or :GTK, see START-GTK-SERVER. `setf` changes it.

#### `(connection-toolkit connection)`

What GTK-server reports with gtk_server_toolkit, e.g. "GTK4". `setf` changes it.

#### `(raw-gtk name &rest arguments)`

Send the command NAME with ARGUMENTS and return the reply as a string. Strings are
quoted, integers and reals are sent as numbers, T and NIL as 1 and 0, objects as
their handle. For anything that needs exact types, use DEFINE-GTK-FUNCTION.

#### `(start-gtk-server &key program log-file make-current event-loop default-css full-screen look)`

Start GTK-server and return the connection. When MAKE-CURRENT is true (the default),
it also becomes *CONNECTION*. When EVENT-LOOP is true (the default), the event loop
thread starts too, so windows are drawn and handlers run; without it, call
PROCESS-EVENTS or RUN. When DEFAULT-CSS is true (the default), the toolkit's style
sheet *DEFAULT-CSS* is loaded. LOG-FILE, if given, makes GTK-server log every command it
receives there. On macOS, the green button of a window zooms it, unless FULL-SCREEN is
true: GTK cannot take a window out of full screen again there.

LOOK is :MACOS (the default on macOS) or :GTK (elsewhere). :MACOS uses macOS's system
font at its size, follows the system's light or dark appearance, puts macOS's own window
buttons in header bars, and loads *MACOS-CSS*, which gives controls macOS's colours and
shapes. :GTK is GTK's own theme, Adwaita.

#### `(stop-gtk-server &optional connection)`

Ask GTK-server to exit and clean up. Does nothing if it already stopped.

#### `(with-batch (&optional connection) &body body)` *macro*

Run BODY with the calls that return nothing (setting properties, adding children,
connecting signals) queued and sent together when BODY ends, several times faster than
one at a time. A call that returns a value sends the queue first, so it sees the effect
of the queued calls. Holds the connection's lock like WITH-GUI.

Errors in queued commands appear when the queue is sent, naming the command: a wrong
reply signals GTK-SERVER-PROTOCOL-ERROR, GTK-server stopping signals GTK-SERVER-DIED.
Commands are sent in chunks (*BATCH-CHUNK-BYTES*), so the commands after the failed one
in its chunk have run already; later chunks are not sent.

#### `(with-gtk-server (&rest options &key program log-file event-loop default-css full-screen look) &body body)` *macro*

Run BODY with a new GTK-server as *CONNECTION*, and stop it afterwards. OPTIONS are
those of START-GTK-SERVER.

#### `(with-gui (&optional connection) &body body)` *macro*

Run BODY holding the connection's lock, so that its calls are not interleaved with
calls from other threads.

## Events and the event loop

#### `*handler-errors*` *variable*

What happens when a handler signals an error: :PRINT prints it and goes on with the next
event; :DEBUG enters the debugger.

#### `*poll-interval*` *variable*

Seconds the event loop waits between pumps.

#### `(add-loop-task function &optional connection)`

Make PROCESS-EVENTS call FUNCTION, without arguments, after dispatching. FUNCTION
returns the seconds until it wants to be called again, or NIL to be removed. The event
loop thread then calls it on time even when that is sooner than *POLL-INTERVAL*.

#### `(define-handler name ((window-var window-class) &optional widget-var &rest keys) &body body)` *macro*

Define a handler method: NAME is called with the window, the widget and the event data
as keywords. Leave out what the handler does not use.

  (define-handler greet ((w greeter)) ...)
  (define-handler digit ((w calculator) button) ...)
  (define-handler paint ((w sketch) canvas &key x y) ...)

#### `(dispatch-events &optional connection)`

Call the generic functions for the queued events, in order. The connection's lock is
held while a handler runs, so its calls are not interleaved with other threads' calls.

#### `(event-handler object initarg)`

The handler for INITARG's event (like :ON-CLICK) on OBJECT, or NIL.

#### `(open-windows &optional connection)`

The windows of CONNECTION that are not destroyed.

#### `(process-events &optional connection)`

Pump and dispatch once in the current thread, then run the loop tasks. Returns the
seconds until a loop task wants to run again, or NIL.

#### `(pump &optional connection)`

Run GTK's main loop until it is idle, and queue the events it reports. Returns the
number of events queued. Any thread may pump.

#### `(remove-loop-task function &optional connection)`



#### `(run &key connection until)`

Pump and dispatch in the current thread until UNTIL returns true, by default until no
window is open. For scripts; at the REPL the event loop thread does this.

#### `(start-event-loop &optional connection)`

Start the event loop thread for CONNECTION: it pumps and dispatches every
*POLL-INTERVAL* seconds until STOP-EVENT-LOOP or until GTK-server stops.

#### `(stop-event-loop &optional connection)`

Stop CONNECTION's event loop thread and wait for it, unless called from it.

#### `(window-of widget)`

The window WIDGET is in: through the containers, or else through GTK's root widget.

## Windows and layouts

#### `(build-layout window)`

Create WINDOW's contents. DEFINE-WINDOW defines a method for a window
class with a :LAYOUT; it runs when the window is created.

#### `(define-window name superclasses slots &rest options)` *macro*

Define the window class NAME (a subclass of WINDOW, or of SUPERCLASSES) with the
application's SLOTS and these OPTIONS:

  (:layout form)          the window's contents, see the layout language above;
                          each part with a :NAME becomes a slot with a reader
  (:header-bar form)      a header-bar form, which becomes the window's title bar
  (:default-size w h)     the window's initial size
  (:documentation string)
  (:initarg value)        any other option is a default initarg, like (:title "Greeter")

The outermost container of the layout gets a margin of 12 unless it has one.

#### `(open-window class &rest initargs)`

Create a window of CLASS with INITARGS, show it, and return it.

## Containers

#### `(add-child container child &key position column row width height pack tab &allow-other-keys)`

Add CHILD to CONTAINER. Grids take :COLUMN, :ROW, :WIDTH and :HEIGHT; the
default row is the next free one, so children without positions are stacked. Notebooks
take :TAB, the tab's text; header bars :PACK, :START, :END or :TITLE; list boxes
:POSITION. A header bar added to a window becomes its title bar.

#### `(current-child notebook)`

The child whose tab is shown. SETF shows another one.

#### `(destroy object)`

Destroy OBJECT's GTK object, and the widgets it contains. The Lisp
instances stay, but cannot be used anymore.

#### `(remove-child container child)`

Remove CHILD from CONTAINER. CHILD stays usable and can be added again.

#### `(tab-label notebook child)`

The text on CHILD's tab in NOTEBOOK. SETF changes it.

## Objects and properties

#### `(children gtk-object)`

The widgets added to this container with ADD-CHILD, in order. `setf` changes it.

#### `(container gtk-object)`

The container this widget was added to with ADD-CHILD. `setf` changes it.

#### `(define-gtk-class name superclasses properties &optional options)` *macro*

Define the Lisp class NAME for a GTK class, with accessors for its PROPERTIES.

Each property is (lisp-name :property "gtk-name" :type type ...), with :getter,
:getter-type, :enum, :object-type, :read-only, :write-only and :construct-only as
written by the generator. OPTIONS is (:gtk-type "GtkLabel" :get-type
"gtk_label_get_type" [:abstract t]).

#### `(find-object handle &optional connection)`

The Lisp instance for HANDLE: the one the toolkit made, or a new instance of the nearest
class the toolkit knows, found from the object's GType. NIL for a NULL handle.

#### `(gtk-call c-name result types &rest values)`

Call the C function C-NAME, which returns RESULT, with VALUES of the argument TYPES, and
return its result. Types are :int, :long, :double, :bool, :string, :widget (a toolkit
object or a handle), :pointer (a handle) and :void (as RESULT only); :null passes NULL
and takes no value. For a function called often, DEFINE-GTK-FUNCTION gives it a name.

  (gtk-call "gtk_widget_get_width" :int '(:widget) button)

#### `(object-forgotten object)`

Called when OBJECT's GTK object is gone, before its handle is cleared.
Methods release what the Lisp side holds for it, like a canvas's memory.

#### `(part-name gtk-object)`

The :NAME the object was given, like RESULT in a window's layout. `setf` changes it.

#### `(property object name &optional type)`

OBJECT's GTK property NAME (a string like "margin-start"). TYPE is needed only for
properties the toolkit does not know.

## Widget data

#### `(date calendar)`

The selected day of CALENDAR, as (year month day), with months from 1 to
12. SETF selects another day.

#### `(filename picture)`

The image file PICTURE shows, or NIL.

#### `(items drop-down)`

The choices of DROP-DOWN, as a list of strings.

#### `(maximum widget)`

The largest value of a scale or spin button.

#### `(minimum widget)`

The smallest value of a scale or spin button.

#### `(selected-text drop-down)`

The selected choice of DROP-DOWN, or NIL if none is selected.

#### `(step-size widget)`

How much the arrow keys change the value of a scale or spin button.

## Lists

#### `*list-row-template*` *variable*

The GtkBuilder template for a row of a list-view: a label showing the item's string.

#### `(selected-child list-box)`

The child of LIST-BOX whose row is selected, or NIL.

#### `(selected-children list-box)`

The children of LIST-BOX whose rows are selected, in order: with
:SELECTION-MODE :MULTIPLE there can be several.

## Tables

#### `(add-row view row)`

Add ROW, a list of values, to VIEW. Returns its index in ROWS.

#### `(cell view index column)`

The value in COLUMN of the row at INDEX. SETF changes it on screen too.

#### `(row-at view index)`

The row of VIEW at INDEX in ROWS.

#### `(rows view)`

The rows of VIEW, each a list of values, in the order they were given
(not as sorted on screen). A row can hold more values than VIEW has columns: the others
are kept for the program, and not shown.

#### `(selected-row view)`

The selected row of VIEW, or NIL.

#### `(sort-by view column &optional direction)`

Sort VIEW by COLUMN (an index), in DIRECTION :ASCENDING or :DESCENDING,
as a click on the column's title does. A COLUMN of NIL shows the rows as given.

## Menus and shortcuts

#### `(action-enabled widget handler)`

True if the menu items and shortcuts of HANDLER in WIDGET can be used.
SETF to NIL greys the items out and disables the shortcuts.

#### `(action-handler menu-action)`



#### `(action-owner menu-action)`

The widget whose action group holds the action. 

#### `(action-state widget handler)`

Whether HANDLER's toggle item in WIDGET is checked, or which of its radio
items is chosen (its value). SETF changes it, which calls the handler, as choosing the
item does.

#### `(add-shortcut widget trigger handler)`

Call HANDLER, with the window and WIDGET, when the keys TRIGGER are pressed anywhere in
WIDGET's window. TRIGGER is like "<Primary>s": <Primary> is Command on macOS and
Control elsewhere; there are also <Control>, <Shift>, <Alt> and <Meta>, and keys like
F5, Delete or Escape.

#### `(menu widget)`

The menu of a menu-bar or menu-button, as given. SETF replaces it.

A menu is a list of items:
  ("Label" handler)               calls HANDLER when chosen
  ("Label" handler :shortcut "<Primary>o")   also when the keys are pressed
  ("Label" handler :toggle t)     a check item; :CHECKED T to start checked
  ("Label" handler :radio value)  one of the items of HANDLER, VALUE when chosen;
                                    :CHECKED T for the one chosen first
  ("Label" item ...)              a submenu
  :separator                       a line between groups of items
Any item can have :ENABLED NIL. A menu-bar's items are submenus, like ("File" ...).

#### `(menu-chosen action &key state &allow-other-keys)`

A menu item or shortcut ran ACTION. The default method calls its handler
with the window, the widget the menu belongs to, and :STATE for toggles (T or NIL) and
radio items (the item's value).

## Dialogs

#### `(ask-question message &key detail buttons default cancel parent)`

Show MESSAGE, and DETAIL in smaller text below it, with BUTTONS (a list of labels), and
return the label of the button the user chose. DEFAULT is the label of the button that
Enter chooses, by default the last one. CANCEL is the label returned when the dialog is
closed without a choice, with Escape for example; without one, that returns NIL.

#### `(choose-color &key initial title alpha parent)`

Let the user choose a colour, and return it as (red green blue alpha), each from 0 to 1,
or NIL if the dialog was cancelled. INITIAL is a colour to start with, as a CSS string
like "#3366cc" or a list like the result. With ALPHA true, the user can choose the
opacity too.

#### `(choose-file &key mode title folder name filters parent)`

Let the user choose a file, and return its pathname, or NIL if the dialog was cancelled.
MODE is :OPEN, :SAVE, :FOLDER (returns a directory pathname) or :OPEN-MULTIPLE (returns
a list of pathnames). FOLDER is the directory to start in, NAME the suggested file name
for :SAVE. FILTERS is a list of ("Text files" "*.txt" "*.md"): a name and patterns.
The dialog is shown over PARENT, by default the active window.

#### `(choose-font &key initial title parent)`

Let the user choose a font, and return its description, like "Sans Bold 12" (which
CSS and Pango understand), or NIL if the dialog was cancelled. INITIAL is a description
to start with.

#### `(font-css description)`

CSS declarations for the font DESCRIPTION, like "Sans Bold 12" from CHOOSE-FONT:
"font-family: \"Sans\"; font-size: 12pt; font-weight: 700; font-style: normal;".
GTK styles widgets with CSS, which does not take Pango's descriptions.

#### `(show-message message &key detail parent)`

Show MESSAGE, and DETAIL below it, with an OK button, and wait until it is closed.

## Appearance

#### `*default-css*` *variable*

The toolkit's style sheet, loaded when GTK-server starts. Its classes can be given to
any widget with :CSS-CLASS.

#### `*macos-css*` *variable*

The style sheet of the :MACOS look (see START-GTK-SERVER). Loaded at :SETTINGS
priority: over GTK's theme, under the application's own LOAD-CSS.

#### `(add-css-class widget css-class)`

Give WIDGET the CSS class CSS-CLASS, a string, so that rules for it apply.

#### `(css-class-p widget css-class)`

True if WIDGET has the CSS class CSS-CLASS.

#### `(load-css css &key priority)`

Use the CSS rules in CSS, a string or the pathname of a .css file, for all windows.
Returns the style provider, for UNLOAD-CSS. PRIORITY is one of :FALLBACK, :THEME,
:SETTINGS, :APPLICATION (the default) and :USER, or GTK's number.

#### `(remove-css-class widget css-class)`

Take the CSS class CSS-CLASS from WIDGET.

#### `(save-widget-image widget file &key scale)`

Save a picture of WIDGET, as GTK draws it now, as the PNG FILE. WIDGET must be shown.
SCALE is pixels per point; by default that of the screen, so 2 on a Retina display.

#### `(set-application-icon file)`

Show the image FILE (PNG, JPEG, ICNS, ...) as the application's icon in the macOS Dock.
Call it after the first window was created. Returns true if the icon was set. Elsewhere
than on macOS it does nothing. It needs gtk-server-jetmonk: other GTK-servers do not know
gtk_server_macos_icon and stop with an error.

#### `(unload-css provider)`

Stop using the rules of PROVIDER, which LOAD-CSS returned.

## The canvas (system cl-ez-gtk-server/canvas)

#### `(animate canvas function &key fps)`

Call FUNCTION with CANVAS and the seconds since the animation started, FPS times a
second, with cairo:*context* drawing on CANVAS, and refresh the canvas after each call.
FUNCTION runs in the event loop (or wherever PROCESS-EVENTS or RUN runs), between
handlers, so it must take well under a frame's time. The animation stops when FUNCTION
returns :STOP, with STOP-ANIMATION, or when the canvas is destroyed. Returns the
animation.

#### `(animation-canvas animation)`



#### `(animation-running-p animation)`



#### `(canvas-context canvas)`

A Cairo context for the surface. 

#### `(canvas-height canvas)`



#### `(canvas-pixels canvas)`

A foreign pointer to the pixels: 4 bytes each, B G R A with
premultiplied alpha (Cairo's ARGB32), CANVAS-STRIDE bytes per row. 

#### `(canvas-size canvas)`

Width and height in pixels, given when the canvas is created. 

#### `(canvas-stride canvas)`



#### `(canvas-surface canvas)`

The Cairo image surface on the pixels. 

#### `(canvas-width canvas)`



#### `(clear-canvas canvas &optional red green blue alpha)`

Fill CANVAS with a colour, white by default. Does not refresh.

#### `(refresh canvas &key pump)`

Show what was drawn on CANVAS. With PUMP true (the default), GTK's main loop runs once,
so the picture reaches the screen at once instead of at the next poll.

#### `(stop-animation animation)`

Stop ANIMATION, which ANIMATE returned.

#### `(with-canvas (canvas) &body body)` *macro*

Run BODY with cairo:*context* drawing on CANVAS, then REFRESH it.

## Calling GTK directly

#### `(define-gtk-function lisp-name c-name result (&rest arguments) &key signal variadic documentation)` *macro*

Define LISP-NAME as a Lisp function calling the C function C-NAME through GTK-server.

RESULT is the result type, ARGUMENTS the argument types in order: either a type, or
(name type) to name the Lisp parameter. :NULL arguments are always passed as NULL and
take no Lisp parameter. VARIADIC is the amount of fixed arguments of a C function with a
variable argument list. SIGNAL is the callback signal of objects the function creates.

  (define-gtk-function window-new "gtk_window_new" :widget ())
  (define-gtk-function window-set-title "gtk_window_set_title" :void
    ((window :widget) (title :string)))

## Enumerations

#### `(define-gtk-enum name c-type kind members)` *macro*

Define the enumeration (KIND :ENUM) or flags (KIND :FLAGS) NAME, the C type C-TYPE,
with MEMBERS as a list of (keyword . value).

#### `(enum-from-value name integer)`

The keyword for INTEGER in the enumeration NAME, or for flags the list of keywords whose
bits are set. Values the table does not know are returned as integers.

#### `(enum-keywords name)`

The keywords of the enumeration or flags NAME, like (:FILL :START :END ...).

#### `(enum-value name value)`

The integer for VALUE in the enumeration or flags NAME. VALUE is a keyword, an integer,
or for flags a list of keywords and integers.

## Conditions

#### `gtk-server-died` *condition*

GTK-server exited, usually because of an error in a command.
GTK-server ends itself on errors such as an unknown function or a wrong
amount of arguments.

#### `(gtk-server-died-command condition)`



#### `(gtk-server-died-error-output condition)`



#### `(gtk-server-died-exit-code condition)`



#### `gtk-server-error` *condition*

Superclass of all errors about the GTK-server connection.

#### `gtk-server-feature-missing` *condition*

The running GTK-server is too old for a feature of the toolkit, which
therefore does not work; the toolkit goes on without it.  MUFFLE-WARNING
silences it.

#### `gtk-server-protocol-error` *condition*

A reply from GTK-server could not be understood.

#### `no-gtk-server` *condition*



#### `property-not-readable` *condition*

A string or object property without a getter function was read.
