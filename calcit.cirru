
{}
  :about "|Machine-generated snapshot. Do not edit directly — changes will be overwritten. Use `calcit query` to inspect and `calcit edit`/`calcit tree` to modify. Run `calcit docs agents --contract` before mutations; use `--full` for first orientation or changed contract digest. Manual edits must follow format and schema conventions, then run `calcit edit format`."
  :package |lagopus
  :entries $ {} $ :default
    {} (:description |) (:init-fn 'lagopus.main/main!) (:mode :js) (:reload-fn 'lagopus.main/reload!) (:target :browser)
      :feature-policy $ {}
      :modules $ [] |quaternion/ |js-ffi/
      :type-slots $ {}
  :files $ {}
    'lagopus.alias $ %{} 'FileEntry
      :defs $ {}
        '*object-cache $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *object-cache ({})
          :examples $ []
          :schema $ quote $ Ref
            Map
              Fn (-> Dynamic) (:features :io)
              , Dynamic
            :open :cache
        'AttrSourceValue $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion AttrSourceValue String Tag Number Bool
          :examples $ []
        'AttributeLayout $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defstruct AttributeLayout (:format String)
            :source $ Map Tag AttrSourceValue
          :examples $ []
          :schema $ quote StructDef
        'IndexChunk $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum IndexChunk (:index Number)
            :children $ List IndexValue
          :examples $ []
          :schema $ quote EnumDef
        'IndexValue $ %{} 'CodeEntry
          :doc "|A numeric index or a nested list of index values."
          :code $ quote $ defunion IndexValue Number (List IndexValue)
          :examples $ []
          :schema $ quote UnionDef
        'IndexedMesh $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion IndexedMesh IndexedVertex (List IndexedMesh)
          :examples $ []
          :schema $ quote UnionDef
        'IndexedVertex $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum IndexedVertex (:vertex quaternion.vector/V3 Number)
          :examples $ []
          :schema $ quote EnumDef
        'NumberArray $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait NumberArray
            .push $ Fn NumberArray Number $ -> Number
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'NumberBuffer $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait NumberBuffer (:length 'Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'VertexAttribute $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion VertexAttribute Number quaternion.vector/V3 (List Number)
          :examples $ []
          :schema $ quote UnionDef
        'VertexFormat $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion VertexFormat Tag String
          :examples $ []
          :schema $ quote UnionDef
        'buffer-format $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn buffer-format (format)
            match (try-decode-map-as format lagopus.alias/VertexFormat)
              (:ok decoded)
                match decoded
                  (String name) name
                  (Tag tag)
                    match tag (:float32 |float32) (:float32x2 |float32x2) (:float32x3 |float32x3) (:float32x4 |float32x4) (:uint32 |uint32)
                      _ $ do (eprintln "|Unknown format" format) |float32
              (:err _invalid)
                do (eprintln "|Unknown format" format) |float32
          :examples $ []
          :schema $ quote $ Fn Input (-> String) (:generics Input) (:features :io)
        'checked-cached-object $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn checked-cached-object (value)
            try
              match
                js-value:as-object $ js-value:from value
                (:some obj) (contract/expect-object "|cached renderer host object" obj)
                (:none) (raise "|Expected a cached renderer host object")
              fn (_err) (raise "|Expected a cached renderer host object")
          :examples $ []
          :schema $ quote $ Fn Input (-> JsObject) (:generics Input) (:features :js-ffi)
        'clear-object-cache! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn clear-object-cache! ()
            reset! *object-cache $ {}
            , &unit
          :examples $ []
        'collect-array! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn collect-array! (chunk collect!)
            match chunk
              (:index index) (collect! index)
              (:children children) (collect-index-values! children collect!)
            , &unit
          :examples $ []
          :schema $ quote $ Fn IndexChunk
            Fn Number $ -> Unit
            -> Unit
          :tests $ [] $ %{} 'TestEntry (:name |nested-index-order)
            :code $ quote $ let
                input $ decode-index-chunk $ [] 0
                  [] 2 ([] 1 2) ([])
                  , 3
                output $ ref $ assert-type ([]) (List Number)
                collect! $ fn (index)
                  hint-fn $ Fn Number $ -> Unit
                  swap! output append index
                  , &unit
              collect-array! input collect!
              collect-array! (decode-index-chunk 7) collect!
              assert= ([] 0 2 1 2 3 7) @output
            :tags $ #{} :unit
        'collect-from-records! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn collect-from-records! (data field idx write!)
            cond
                list? data
                &doseq (x data) (collect-from-records! x field idx write!)
              (enum? data)
                let
                    tag $ .unwrap $ nth data 0
                    xs $ .unwrap $ nth data (inc idx)
                  if
                    not $ &= :vertex tag
                    eprintln "|expected :vertex tag" data
                  write-attribute! xs write!
              (map? data)
                let
                    row $ decode-map-as data $ Map Tag Dynamic
                  write-attribute!
                    .unwrap $ get row field
                    , write!
              true $ raise "|unknown data"
            , &unit
          :examples $ []
          :schema $ quote $ Fn Input Tag Number
            Fn Number $ -> Unit
            -> Unit
            :generics Input
            :features :io
            :open :decode
        'collect-index-values! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn collect-index-values! (values collect!)
            &doseq (value values)
              match value
                (Number index) (collect! index)
                (List children) (collect-index-values! children collect!)
            , &unit
          :examples $ []
          :schema $ quote $ Fn (List IndexValue)
            Fn Number $ -> Unit
            -> Unit
        'count-recursive $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn count-recursive (xs)
            if (list? xs)
              reduce xs 0 $ fn (acc y)
                + acc $ count-recursive y
              , 1
          :examples $ []
          :schema $ quote $ Fn T (-> Number) (:generics T) (:open :reflect)
        'create-object! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn create-object! (options attrs-list vertices-size buffers)
            let
                indices $ get options :indices
                textures $ match
                  present-option $ get options :textures
                  (:some value) value
                  (:none) ([])
              contract/expect-object |renderer $ createRenderer $ js-object
                :shader $ inject-shader-snippets $ decode-map-as
                  .unwrap $ get options :shader
                  , 'String
                :topology $ to-string $ decode-map-as
                  .unwrap $ get options :topology
                  , 'Tag
                :attrsList $ calcit.js/to-js-data attrs-list
                :verticesLength vertices-size
                :vertices $ calcit.js/js-array & buffers
                :hitRegion nil
                :indices $ match (present-option indices)
                  (:none) js/undefined
                  (:some indices)
                    let
                        arr $ js-cast (calcit.js/js-array) NumberArray
                        collect! $ fn (x)
                          hint-fn $ Fn Number (-> Unit) (:features :js-ffi)
                          arr .push x
                          , &unit
                      collect-array! (decode-index-chunk indices) collect!
                      contract/expect-object |index-buffer $ u32buffer $ contract/expect-object |index-values arr
                :getParams $ match (get options :get-params)
                  (:some value) value
                  (:none) js/null
                :textures $ calcit.js/js-array & $ map
                  decode-map-as textures $ List Dynamic
                  fn (texture)
                    hint-fn $ Fn Dynamic (-> Texture) (:features :js-ffi)
                    js-cast texture 'lagopus.gpu/Texture
                :label $ match (get options :label)
                  (:some value) value
                  (:none) js/null
                :computeOptions $ match (get options :compute-options)
                  (:some value) value
                  (:none) js/null
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag Dynamic)
            List $ Map Tag AttrSourceValue
            , Number (List NumberBuffer) (-> JsObject) (:features :js-ffi)
        'decode-index-chunk $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn decode-index-chunk (value)
            if (list? value)
              IndexChunk :children $ decode-map-as value $ List IndexValue
              IndexChunk :index $ decode-map-as value Number
          :examples $ []
          :schema $ quote $ Fn T (-> IndexChunk) (:generics T) (:open :decode)
          :tests $ [] $ %{} 'TestEntry (:name |rejects-invalid-nested-index)
            :code $ quote $ assert= true
              try
                do
                  decode-index-chunk $ [] 0 $ [] 1 ([] |invalid-index)
                  , false
                fn (message)
                  hint-fn $ Fn String $ -> Bool
                  , true
            :tags $ #{} :unit
        'decode-vertex-attribute $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn decode-vertex-attribute (value)
            cond
                enum? value
                match value $
                  :v3 x y z
                  quaternion.vector/v3 (decode-map-as x Number) (decode-map-as y Number) (decode-map-as z Number)
              (list? value)
                decode-map-as value $ List Number
              true $ decode-map-as value Number
          :examples $ []
          :schema $ quote $ Fn Input (-> VertexAttribute) (:generics Input) (:open :decode)
        'expand-attr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn expand-attr (x)
            if (enum? x)
              {}
                :field $ decode-map-as
                  .unwrap $ nth x 1
                  , 'Tag
                :format $ decode-map-as
                  .unwrap $ nth x 0
                  , lagopus.alias/VertexFormat
              decode-map-as x $ Map Tag AttrSourceValue
          :examples $ []
          :schema $ quote $ Fn Input
            -> $ Map Tag AttrSourceValue
            :generics Input
            :open :decode
        'group $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn group (a & children)
            if
              not $ or
                .none? $ present-option $ Some a
                &= a $ {}
              eprintln "|group options is not used at current" a
            let
                make-group $ unsafe-coerce lagopus/group $ Fn Nil & (JsNullish JsObject) (-> JsObject)
              make-group nil & children
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Options
            & $ JsNullish JsObject
            -> JsObject
            :generics Options
            :features :io :js-ffi
        'inject-shader-snippets $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn inject-shader-snippets (code)
            -> code (browser/replace-first "|#import lagopus::simplex" wgsl-simplex) (browser/replace-first "|#import lagopus::perspective" wgsl-perspective) (browser/replace-first "|#import lagopus::colors" wgsl-colors) (browser/replace-first "|#import lagopus::rand" wgsl-rand) (browser/replace-first "|#import lagopus::rotation" wgsl-rotation) (browser/replace-first "|#import lagopus::hsluv" wgsl-hsluv)
          :examples $ []
          :schema $ quote $ Fn String (-> String)
        'invoke-legacy-writer! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn invoke-legacy-writer! (writer collect!)
            if (fn? writer) (writer collect!) (raise "|Expected object writer function")
            , &unit
          :examples $ []
          :schema $ quote $ Fn Input
            Fn (List Vertex) (-> Unit)
            -> Unit
            :generics Input Vertex
            :open :decode
        'make-empty-js-arrays $ %{} 'CodeEntry
          :doc "|create nested array of js, as placeholder for attributes data"
          :code $ quote $ defn make-empty-js-arrays (n)
            calcit.js/js-array & $ map (range n)
              fn (_idx)
                hint-fn $ Fn Number (-> JsObject) (:features :js-ffi)
                calcit.js/js-array
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Number (-> JsObject) (:features :js-ffi)
        'memo-object $ %{} 'CodeEntry
          :doc "|Memoize a zero-argument callback using its original function identity, then check that the cached value is a renderer host object."
          :code $ quote $ defn memo-object (f)
            let
                cached $ &map:get @*object-cache f
                value $ match cached
                  (:some v) v
                  (:none)
                    let
                        v $ f
                      reset! *object-cache $ assoc @*object-cache f v
                      , v
              checked-cached-object value
          :examples $ []
          :schema $ quote $ Fn
            Fn (-> R) (:features :io)
            -> JsObject
            :generics R
            :features :io :js-ffi :state
          :tests $ [] $ %{} 'TestEntry (:name |reject-cached-calcit-values)
            :code $ quote $ let
                calls $ ref 0
                make! $ fn () (swap! calls inc) 42
                reject! $ fn () $ try (memo-object make!)
                  fn (message) message
              assert= "|Expected a cached renderer host object" $ reject!
              assert= "|Expected a cached renderer host object" $ reject!
              assert= 1 @calls
        'object $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn object (options)
            let
                attrs-list $ map
                  decode-map-as
                    .unwrap $ get options :attrs-list
                    List Dynamic
                  , read-attribute-layout
                data $ .unwrap $ get options :data
                vertices-size $ count-recursive data
                buffers $ map-indexed attrs-list $ fn (idx attr)
                  hint-fn $ Fn Number AttributeLayout (-> NumberBuffer) (:features :js-ffi)
                  let
                      buffer $ js-cast
                        newBufferFormatLength (attr :format) vertices-size
                        , lagopus.alias/NumberBuffer
                      *offset $ ref 0
                      field $ decode-map-as
                        .unwrap $ get (attr :source) :field
                        , 'Tag
                      write! $ fn (x)
                        hint-fn $ Fn Number (-> Unit) (:features :js-ffi)
                        calcit.js/aset buffer @*offset x
                        swap! *offset inc
                        , &unit
                    collect-from-records! data field idx write!
                    if
                      not= @*offset $ .-length buffer
                      eprintln "|buffer size guessed incorrectly"
                    , buffer
              create-object! options
                map attrs-list $ fn (attr) (attr :source)
                , vertices-size buffers
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag Dynamic) (-> JsObject) (:features :io :js-ffi)
        'object-writer $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn object-writer (options)
            object-writer-with options
              fn (collect!)
                let
                    writer $ .unwrap $ get options :writer
                  invoke-legacy-writer! writer collect!
                , &unit
              fn (record idx)
                let
                    data $ .unwrap $ nth record (inc idx)
                  if
                    not $ &= :vertex $ .unwrap (nth record 0)
                    eprintln "|expected :vertex tag" record
                  decode-vertex-attribute data
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag Dynamic) (-> JsObject) (:features :io :js-ffi)
        'object-writer-with $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn object-writer-with (options writer attribute-at)
            let
                attrs-list $ map
                  decode-map-as
                    .unwrap $ get options :attrs-list
                    List Dynamic
                  , read-attribute-layout
                attribute-count $ count attrs-list
                attribute-indices $ range attribute-count
                bundles $ make-empty-js-arrays attribute-count
                *counter $ ref 0
                collect! $ fn (chunk)
                  hint-fn $ Fn (List Vertex) (-> Unit) (:features :js-ffi)
                  &doseq (record chunk) (swap! *counter inc)
                    &doseq (idx attribute-indices)
                      let
                          arr $ js-cast (calcit.js/aget bundles idx) NumberArray
                          write! $ fn (value)
                            hint-fn $ Fn Number (-> Unit) (:features :js-ffi)
                            arr .push value
                            , &unit
                        pack-vertex-attribute! (attribute-at record idx) write!
                  , &unit
              writer collect!
              let
                  buffers $ map-indexed attrs-list $ fn (idx attr)
                    hint-fn $ Fn Number AttributeLayout (-> NumberBuffer) (:features :js-ffi)
                    js-cast
                      newBufferFormatArray (attr :format)
                        contract/expect-object |vertex-array $ calcit.js/aget bundles idx
                      , lagopus.alias/NumberBuffer
                create-object! options
                  map attrs-list $ fn (attr) (attr :source)
                  , @*counter buffers
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag Dynamic)
            Fn
              Fn (List Vertex) (-> Unit)
              -> Unit
            Fn Vertex Number $ -> VertexAttribute
            -> JsObject
            :generics Vertex
            :features :io :js-ffi
        'pack-vertex-attribute! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn pack-vertex-attribute! (attribute write!)
            match attribute
              (Number value) (write! value)
              (V3 vector)
                match vector $
                  :v3 x y z
                  do (write! x) (write! y) (write! z)
              (List values)
                &doseq (value values) (write! value)
            , &unit
          :examples $ []
          :schema $ quote $ Fn VertexAttribute
            Fn Number $ -> Unit
            -> Unit
        'present-option $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn present-option (value)
            match value
              (:none) None
              (:some item)
                if (nil? item) None $ Some item
          :examples $ []
          :schema $ quote $ Fn (Option T)
            -> $ Option T
            :generics T
            :open :decode
          :tests $ [] $ %{} 'TestEntry (:name |preserves-false-and-zero)
            :code $ quote $ do
              assert= None $ present-option None
              assert= None $ present-option $ Some nil
              assert= (Some false)
                present-option $ Some false
              assert= (Some 0)
                present-option $ Some 0
        'read-attribute-layout $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn read-attribute-layout (raw)
            let
                source $ expand-attr raw
              AttributeLayout :format
                buffer-format $ .unwrap $ get source :format
                , :source source
          :examples $ []
          :schema $ quote $ Fn Input (-> AttributeLayout) (:generics Input) (:features :io)
          :tests $ [] $ %{} 'TestEntry (:name |preserves-shorthand-and-extra-fields)
            :code $ quote $ let
                raw $ {} (:field :position) (:format |float32x2) (:offset 8)
                layout $ read-attribute-layout raw
                shorthand $ read-attribute-layout $ :: :float32x3 :position
              assert= |float32x2 $ layout :format
              assert= raw $ layout :source
              assert= |float32x3 $ shorthand :format
              assert=
                {} (:field :position) (:format :float32x3)
                shorthand :source
            :tags $ #{} :unit
        'wgsl-colors $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-colors (inline-shader |lagopus-colors)
          :examples $ []
          :schema $ quote String
        'wgsl-hsluv $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-hsluv (inline-shader |lagopus-hsluv)
          :examples $ []
          :schema $ quote String
        'wgsl-perspective $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-perspective (inline-shader |lagopus-perspective)
          :examples $ []
          :schema $ quote String
        'wgsl-rand $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-rand (inline-shader |lagopus-rand)
          :examples $ []
          :schema $ quote String
        'wgsl-rotation $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-rotation (inline-shader |lagopus-rotation)
          :examples $ []
          :schema $ quote String
        'wgsl-simplex $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-simplex (inline-shader |lagopus-simplex)
          :examples $ []
          :schema $ quote String
        'write-attribute! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn write-attribute! (xs write!)
            pack-vertex-attribute! (decode-vertex-attribute xs) write!
          :examples $ []
          :schema $ quote $ Fn Input
            Fn Number $ -> Unit
            -> Unit
            :generics Input
          :tests $ [] $ %{} 'TestEntry (:name |packs-scalar-list-and-vectors)
            :code $ quote $ let
                values $ ref $ assert-type ([]) (List Number)
                write! $ fn (value)
                  hint-fn $ Fn Number $ -> Unit
                  swap! values append value
                  , &unit
              write-attribute! 1 write!
              write-attribute! ([] 2 3) write!
              write-attribute! (:: :v3 4 5 6) write!
              write-attribute! (quaternion.vector/v3 7 8 9) write!
              assert=
                [] 1 2 3 4 5 6 7 8 9
                , @values
            :tags $ #{} :unit
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.alias
          :require
            |@triadica/lagopus :refer $ createRenderer u32buffer newBufferFormatLength newBufferFormatArray
            |@triadica/lagopus :as lagopus
            lagopus.config :refer $ inline-shader
            lagopus.browser :as browser
            lagopus.gpu :refer $ Texture
            js-ffi.contract :as contract
    'lagopus.browser $ %{} 'FileEntry
      :defs $ {}
        'Canvas $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait Canvas (:width 'Number) (:height 'Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'Document $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait Document
            .query-selector $ Fn lagopus.browser/Document String $ -> (JsNullish lagopus.browser/Canvas)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'MobileInfo $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait MobileInfo (:any 'Bool)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'TextHost $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait TextHost
            .replace $ Fn TextHost String String $ -> String
            .slice $ Fn TextHost Number $ -> String
            .pad-start $ Fn TextHost Number String $ -> String
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'Window $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait Window
            :onresize $ Fn JsObject $ -> Unit
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
            :writable $ #{} :onresize
          :schema $ quote Trait
        'atan2 $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn atan2 (y x)
            contract/expect-number |Math.atan2 $ js/Math.atan2 y x
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Number Number (-> Number) (:features :js-ffi)
        'parse-color-channel $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn parse-color-channel (text)
            contract/expect-number |parseFloat $ js/parseFloat text
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn String (-> Number) (:features :js-ffi)
        'query-canvas! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn query-canvas! ()
            let
                document-host $ js-cast js/document Document
                canvas $ document-host .query-selector |canvas
              if (js-nullish? canvas) (raise "|Missing canvas element") (js-cast canvas Canvas)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Canvas) (:features :js-ffi)
        'rand $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn rand (n)
            * (host/random) n
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Number (-> Number) (:features :js-ffi)
        'rand-shift $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn rand-shift (n dn)
            + (- n dn)
              * 2 dn $ host/random
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Number Number (-> Number) (:features :js-ffi)
        'read-mobile-info! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn read-mobile-info! ()
            let
                detect $ unsafe-coerce ismobile $ :: 'Fn
                  {}
                    :args $ [] 'JsObject
                    :return MobileInfo
              detect $ unsafe-coerce js/window.navigator JsObject
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> MobileInfo) (:features :js-ffi)
        'replace-first $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn replace-first (text pattern replacement)
            contract/expect-string |String.replace $ js/String.prototype.replace.call text pattern replacement
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn String String String (-> String) (:features :js-ffi)
        'set-resize-handler! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-resize-handler! (handler)
            let
                window-host $ js-cast js/window Window
              calcit.js/js-set window-host :onresize handler
              , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn
            Fn JsObject $ -> Unit
            -> Unit
            :features :js-ffi
        'stitch-pattern $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn stitch-pattern (value)
            let
                binary $ &number:display-by value 2
                digits $ .slice binary 2 None
              .pad-left digits 32 |0
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Number (-> String) (:features :js-ffi)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.browser
          :require (|ismobilejs :default ismobile) (js-ffi.browser :as host) (js-ffi.contract :as contract)
    'lagopus.comp.button $ %{} 'FileEntry
      :defs $ {}
        'Motion $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait Motion
            .at $ Fn lagopus.comp.button/Motion Number $ -> (JsNullish Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'comp-button $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-button (props on-click)
            let
                position $ v3-js $ lagopus.math/require-v3
                  .unwrap $ get props :position
                host-props $ contract/expect-object |button-props $ calcit.js/to-js-data (assoc props :position position)
                create! $ unsafe-coerce compButton $ Fn JsObject
                  Fn JsObject
                    Fn Op $ -> Unit
                    -> Unit
                  -> JsObject
              create! host-props on-click
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag Dynamic)
            Fn JsObject
              Fn Op $ -> Unit
              -> Unit
            -> JsObject
            :generics Op
            :features :js-ffi
        'comp-drag-point $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-drag-point (props on-drag)
            let
                color $ get props :color
                position $ get props :position
                create! $ unsafe-coerce compDragPoint $ Fn JsObject
                  Fn lagopus.comp.button/Motion
                    Fn Op $ -> Unit
                    -> Unit
                  -> JsObject
                host-props $ js-object
                  :color $ match color
                    (:some value) (calcit.js/to-js-data value)
                    (:none) js/null
                  :position $ match position
                    (:none)
                      do (eprintln "|unknown position" nil) (calcit.js/js-array 10 0 0)
                    (:some position)
                      if (enum? position)
                        v3-js $ lagopus.math/require-v3 position
                        if (list? position) (calcit.js/to-js-data position)
                          do (eprintln "|unknown position" position) (calcit.js/js-array 10 0 0)
              create! host-props $ fn (move d!)
                hint-fn $ Fn Motion
                  Fn Op $ -> Unit
                  -> Unit
                  :features :js-ffi
                on-drag
                  v3
                    .unwrap $ js-nullish->option $ move .at 0
                    .unwrap $ js-nullish->option $ move .at 1
                    .unwrap $ js-nullish->option $ move .at 2
                  , d!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag Dynamic)
            Fn quaternion.vector/V3
              Fn Op $ -> Unit
              -> Unit
            -> JsObject
            :generics Op
            :features :io :js-ffi
            :open :decode
        'comp-flat-button $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-flat-button (props on-click)
            let
                position $ v3-js $ lagopus.math/require-v3
                  .unwrap $ get props :position
                host-props $ contract/expect-object |flat-button-props $ calcit.js/to-js-data (assoc props :position position)
                create! $ unsafe-coerce compFlatButton $ Fn JsObject
                  Fn JsObject
                    Fn Op $ -> Unit
                    -> Unit
                  -> JsObject
              create! host-props on-click
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag Dynamic)
            Fn JsObject
              Fn Op $ -> Unit
              -> Unit
            -> JsObject
            :generics Op
            :features :js-ffi
        'comp-slider $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-slider (props on-slide)
            let
                create! $ unsafe-coerce compSlider $ Fn JsObject
                  Fn lagopus.comp.button/Motion
                    Fn Op $ -> Unit
                    -> Unit
                  -> JsObject
              create!
                contract/expect-object |slider-props $ calcit.js/to-js-data props
                fn (move d!)
                  hint-fn $ Fn Motion
                    Fn Op $ -> Unit
                    -> Unit
                    :features :js-ffi
                  on-slide
                    complex
                      .unwrap $ js-nullish->option $ move .at 0
                      .unwrap $ js-nullish->option $ move .at 1
                    , d!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag Dynamic)
            Fn quaternion.complex/Complex
              Fn Op $ -> Unit
              -> Unit
            -> JsObject
            :generics Op
            :features :js-ffi
        'v3-js $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn v3-js (position)
            match position $
              :v3 x y z
              calcit.js/js-array x y z
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn quaternion.vector/V3 (-> JsObject) (:features :js-ffi)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.comp.button
          :require
            |@triadica/lagopus :refer $ compButton compSlider compDragPoint
            |@triadica/lagopus/lib/comp/button.mjs :refer $ compFlatButton
            quaternion.vector :refer $ v3
            quaternion.complex :refer $ complex
            js-ffi.contract :as contract
    'lagopus.comp.container $ %{} 'FileEntry
      :defs $ {}
        'city-wgsl $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def city-wgsl (inline-shader |city)
          :examples $ []
          :schema $ quote String
        'color-default $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def color-default ([] 1 0 0 1)
          :examples $ []
          :schema $ quote $ List Number
        'comp-bubbles-demo $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-bubbles-demo ()
            let
                area 2000
              comp-bubbles $ {} $ :bubbles
                -> (range 600)
                  map $ fn (idx)
                    [] (rand-shift 0 area) (rand-shift 0 area) (rand-shift 0 area)
                      + 6 $ rand 120
          :examples $ []
          :schema $ quote $ Fn (-> JsObject) (:features :io)
        'comp-city $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-city ()
            object $ {} (:shader city-wgsl)
              :topology $ do :line-strip :triangle-list
              :attrs-list $ [] (:: :float32x2 :position) (:: :float32 :normal-idx) (:: :float32 :idx)
              :data $ let
                  size 40
                  d 160
                ->
                  range
                    inc $ negate size
                    , size
                  map $ fn (x)
                    ->
                      range
                        inc $ negate size
                        , size
                      map $ fn (y)
                        let
                            x0 $ &* d x
                            y0 $ &* d y
                            p0 $ [] x0 y0
                          []
                            [] (:: :vertex p0 0 0) (:: :vertex p0 0 1) (:: :vertex p0 0 2)
                            [] (:: :vertex p0 0 0) (:: :vertex p0 0 2) (:: :vertex p0 0 3)
                            [] (:: :vertex p0 1 0) (:: :vertex p0 1 1) (:: :vertex p0 1 5)
                            [] (:: :vertex p0 1 0) (:: :vertex p0 1 5) (:: :vertex p0 1 4)
                            [] (:: :vertex p0 2 1) (:: :vertex p0 2 2) (:: :vertex p0 2 6)
                            [] (:: :vertex p0 2 1) (:: :vertex p0 2 6) (:: :vertex p0 2 5)
                            [] (:: :vertex p0 3 2) (:: :vertex p0 3 3) (:: :vertex p0 3 6)
                            [] (:: :vertex p0 3 3) (:: :vertex p0 3 7) (:: :vertex p0 3 6)
                            [] (:: :vertex p0 4 0) (:: :vertex p0 4 3) (:: :vertex p0 4 4)
                            [] (:: :vertex p0 4 3) (:: :vertex p0 4 4) (:: :vertex p0 4 7)
                            [] (:: :vertex p0 5 4) (:: :vertex p0 5 5) (:: :vertex p0 5 6)
                            [] (:: :vertex p0 5 4) (:: :vertex p0 5 6) (:: :vertex p0 5 7)
          :examples $ []
          :schema $ quote $ Fn (-> JsObject) (:features :io) (:open :decode)
        'comp-container $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-container (store textures-dict)
            let
                cursor $ []
                states $ decode-map-as
                  .unwrap $ get store :states
                  Map Tag Dynamic
              group ({}) (lagopus.alias/memo-object comp-tabs)
                match
                  .unwrap-or (get store :tab) :lagopus/no-tab
                  :axis $ comp-axis $ Some
                    {} (:n 20) (:unit 20)
                  :mountains $ lagopus.alias/memo-object comp-mountains
                  :city $ lagopus.alias/memo-object comp-city
                  :bends $ group $ {}
                  :cube $ comp-cube $ {}
                    :position $ v3 40 0 0
                    :radius 40
                  :ribbon $ comp-ribbon
                  :necklace $ comp-necklace
                  :sphere $ comp-sphere $ {} (; :topology :line-strip) (:iteration 4) (:radius 160)
                    :color $ [] 0.6 0.9 0.7
                  :plate $ comp-plate $ {} (; :topology :line-strip) (:iteration 20) (:radius 160)
                    :color $ [] 0.04 0.8 0.6
                    :transformer $ fn (i)
                      hint-fn $ Fn quaternion.vector/V3 $ -> quaternion.vector/V3
                      v+ i $ v3 0 0 -10
                    ; :x-direction $ v3 1 0 0
                    ; :y-direction $ v3 0 1 0
                    :chromatism 0.14
                  :control $ comp-control-demo $ >> states :control
                  :stitch $ comp-stitch-demo
                  :bubbles $ comp-bubbles-demo
                  :triangles $ comp-triangles-demo
                  :image $ comp-image-demo textures-dict
                  :kaleidoscope $ comp-kaleidoscope textures-dict
                  _ $ group $ {}
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (Map Tag lagopus.gpu/Texture) (-> JsObject) (:features :io :state) (:open :decode)
        'comp-control-demo $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-control-demo (states)
            let
                cursor $ decode-map-as
                  .unwrap $ get states :cursor
                  List Tag
                state $ decode-map-as
                  match
                    present-option $ get states :data
                    (:some value) value
                    (:none)
                      {} $ :pos $ [] 60 0 0
                  Map Tag lagopus.main/DemoPosition
              group ({})
                comp-slider
                  {} $ :position $ [] 0 0 0
                  fn (change _dispatch!)
                    hint-fn $ Fn quaternion.complex/Complex
                      Fn lagopus.main/DemoOp $ -> Unit
                      -> Unit
                    println |Slide change
                comp-drag-point
                  .merge
                    {} $ :color $ [] 0.6 0.6 1.0 1.0
                    match (get state :pos)
                      (:some value)
                        {} $ :position value
                      (:none) ({})
                  fn (move d!)
                    hint-fn $ Fn quaternion.vector/V3
                      Fn lagopus.main/DemoOp $ -> Unit
                      -> Unit
                    d! $ lagopus.main/DemoOp :state cursor $ assoc state :pos move
                comp-flat-button
                  {}
                    :position $ v3 100 20 0
                    :color $ [] 0.9 0.4 0.5 1
                    :size 40
                  fn (_event _dispatch!)
                    hint-fn $ Fn JsObject
                      Fn lagopus.main/DemoOp $ -> Unit
                      -> Unit
                    println |CLICKED
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (-> JsObject) (:features :io) (:open :decode)
        'comp-mountains $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-mountains ()
            object $ {} (:shader mountains-wgsl)
              :topology $ do :line-strip :triangle-list
              :attrs-list $ [] $ {} (:field :position) (:format |float32x2)
              :data $ let
                  size 80
                  d 32
                ->
                  range
                    inc $ negate size
                    , size
                  map $ fn (x)
                    ->
                      range
                        inc $ negate size
                        , size
                      map $ fn (y)
                        let
                            x0 $ &* d x
                            x1 $ &+ x0 d
                            y0 $ &* d y
                            y1 $ &+ y0 d
                          []
                            []
                              :: :vertex $ [] x0 y0
                              :: :vertex $ [] x1 y0
                              :: :vertex $ [] x1 y1
                            []
                              :: :vertex $ [] x0 y0
                              :: :vertex $ [] x1 y1
                              :: :vertex $ [] x0 y1
          :examples $ []
          :schema $ quote $ Fn (-> JsObject) (:features :io) (:open :decode)
        'comp-necklace $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-necklace ()
            comp-spots $ {} (; :topology :line-strip) (:radius 6) (:vertex-count 8) (:shift 12)
              :points $ -> (range 80)
                map $ fn (idx)
                  let
                      r $ * idx 4
                    [] r
                      * r $ cos $ * 0.1129 idx
                      * r $ sin $ * 0.123 idx
          :examples $ []
          :schema $ quote $ Fn (-> JsObject) (:features :io)
        'comp-ribbon $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-ribbon ()
            comp-curves $ {} (; :topology :line-strip)
              :curves $ [] $ -> (range 400)
                map $ fn (idx)
                  let
                      angle $ * 0.1 idx
                      r 40
                    {}
                      :position $ v3
                        * r $ cos angle
                        * 0.6 idx
                        * r $ sin angle
                      :width 2
          :examples $ []
          :schema $ quote $ Fn (-> JsObject) (:features :io)
        'comp-stitch-demo $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-stitch-demo ()
            group ({})
              comp-stitch $ {} $ :chars ([] 0xf2dfea34 0xc3c4a59d 0x88737645)
          :examples $ []
          :schema $ quote $ Fn (-> JsObject) (:features :io)
        'comp-tabs $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-tabs ()
            group ({})
              comp-button
                {}
                  :position $ v3 0 260 0
                  :color $ [] 0.5 0.5 0.9 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :axis
              comp-button
                {}
                  :position $ v3 40 260 0
                  :color $ [] 0.9 0.4 0.5 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :mountains
              comp-button
                {}
                  :position $ v3 80 260 0
                  :color $ [] 0.8 0.9 0.2 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :city
              comp-button
                {}
                  :position $ v3 120 260 0
                  :color $ [] 0.3 0.9 0.2 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :cube
              comp-button
                {}
                  :position $ v3 160 260 0
                  :color $ [] 0.8 0.0 0.9 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :ribbon
              comp-button
                {}
                  :position $ v3 200 260 0
                  :color $ [] 0.2 0.9 0.6 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :necklace
              comp-button
                {}
                  :position $ v3 240 260 0
                  :color $ [] 0.2 0.9 0.6 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :sphere
              comp-button
                {}
                  :position $ v3 280 260 0
                  :color $ [] 0.9 0.4 0.6 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :plate
              comp-button
                {}
                  :position $ v3 20 220 0
                  :color $ [] 0.7 0.8 0.9 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :control
              comp-button
                {}
                  :position $ v3 60 220 0
                  :color $ [] 0.9 0.7 0.6 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :stitch
              comp-button
                {}
                  :position $ v3 100 220 0
                  :color $ [] 0.9 0.3 0.8 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :bubbles
              comp-button
                {}
                  :position $ v3 140 220 0
                  :color $ [] 0.1 0.6 0.8 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :triangles
              comp-button
                {}
                  :position $ v3 180 220 0
                  :color $ [] 0.9 0.2 0.99 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :image
              comp-button
                {}
                  :position $ v3 220 220 0
                  :color $ [] 0.9 0.8 0.99 1
                  :size 20
                fn (e d!)
                  hint-fn $ Fn JsObject
                    Fn lagopus.main/DemoOp $ -> Unit
                    -> Unit
                  d! $ : tab :kaleidoscope
          :examples $ []
          :schema $ quote $ Fn (-> JsObject) (:features :io)
        'comp-triangles-demo $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-triangles-demo ()
            let
                width 2
              group ({})
                ; comp-polylines $ {} (; :topology :line-strip)
                  :writer $ fn (write!)
                    write! $ []
                      : vertex (v3 0 0 0) width
                      : vertex (v3 100 100 0) width
                      , break-mark
                        : vertex (v3 0 0 10) width
                        : vertex (v3 200 0 10) width
                        : vertex (v3 200 20 0) width
                        : vertex (v3 100 40 0) width
                        : vertex (v3 100 20 200) width
                        , break-mark
                comp-polylines-marked $ {} (; :topology :line-strip)
                  :writer $ fn (write!)
                    hint-fn $ Fn
                      Fn Dynamic $ -> Unit
                      -> Unit
                      :open :decode
                    write! $ []
                      : vertex (v3 0 0 0) width 0
                      : vertex (v3 100 100 0) width 0
                      , break-mark
                        : vertex (v3 0 0 10) width 2
                        : vertex (v3 200 0 10) width 2
                        : vertex (v3 200 20 0) width 2
                        : vertex (v3 100 40 0) width 2
                        : vertex (v3 100 20 200) width 2
                        , break-mark
          :examples $ []
          :schema $ quote $ Fn (-> JsObject) (:features :io :state)
        'mountains-wgsl $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def mountains-wgsl (inline-shader |mountains)
          :examples $ []
          :schema $ quote String
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.comp.container
          :require
            lagopus.alias :refer $ group object present-option
            lagopus.comp.button :refer $ comp-button comp-slider comp-drag-point comp-flat-button
            lagopus.comp.curves :refer $ comp-curves comp-axis comp-polylines comp-polylines-marked break-mark
            lagopus.comp.spots :refer $ comp-spots comp-bubbles
            quaternion.vector :refer $ v+ v3
            lagopus.comp.cube :refer $ comp-cube
            lagopus.comp.sphere :refer $ comp-sphere
            lagopus.comp.plate :refer $ comp-plate
            lagopus.cursor :refer $ >>
            lagopus.comp.stitch :refer $ comp-stitch
            lagopus.config :refer $ inline-shader
            lagopus.comp.image :refer $ comp-image-demo comp-kaleidoscope
            lagopus.browser :refer $ rand rand-shift
    'lagopus.comp.cube $ %{} 'FileEntry
      :defs $ {}
        'comp-cube $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-cube (options)
            let
                base $ lagopus.math/require-v3 $ match
                  present-option $ get options :position
                  (:some value) value
                  (:none) (v3 0 0 0)
                radius $ decode-map-as
                  match
                    present-option $ get options :radius
                    (:some value) value
                    (:none) 80
                  , 'Number
              object $ {} (:shader wgsl-cube)
                :topology $ do :line-strip :triangle-list
                :attrs-list $ [] (:: :float32x3 :position) (:: :float32x3 :metrics)
                :data $ []
                  :: :vertex
                    &v+ base $ v-scale (v3 -1 -1 -1) radius
                    v3 -1 -1 -1
                  :: :vertex
                    &v+ base $ v-scale (v3 -1 1 -1) radius
                    v3 -1 1 -1
                  :: :vertex
                    &v+ base $ v-scale (v3 -1 1 1) radius
                    v3 -1 1 1
                  :: :vertex
                    &v+ base $ v-scale (v3 -1 -1 1) radius
                    v3 -1 -1 1
                  :: :vertex
                    &v+ base $ v-scale (v3 1 -1 -1) radius
                    v3 1 -1 -1
                  :: :vertex
                    &v+ base $ v-scale (v3 1 1 -1) radius
                    v3 1 1 -1
                  :: :vertex
                    &v+ base $ v-scale (v3 1 1 1) radius
                    v3 1 1 1
                  :: :vertex
                    &v+ base $ v-scale (v3 1 -1 1) radius
                    v3 1 -1 1
                :indices $ [] ([] 0 1 2 0 2 3) ([] 0 1 5 0 4 5) ([] 1 2 6 1 6 5) ([] 2 3 6 3 6 7) ([] 0 3 4 3 4 7) ([] 4 5 6 4 6 7)
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (-> JsObject) (:features :io) (:open :decode)
        'wgsl-cube $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-cube (inline-shader |cube)
          :examples $ []
          :schema $ quote String
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.comp.cube
          :require
            lagopus.config :refer $ inline-shader
            lagopus.alias :refer $ object present-option
            quaternion.vector :refer $ &v+ v-cross v-scale v-dot &v- v+ v3
    'lagopus.comp.curves $ %{} 'FileEntry
      :defs $ {}
        'AxisStrokeInput $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion AxisStrokeInput AxisStrokePoint PolylineBreak
          :examples $ []
          :schema $ quote UnionDef
        'AxisStrokePoint $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum AxisStrokePoint (:vertex quaternion.vector/V3 Number Number)
          :examples $ []
          :schema $ quote EnumDef
        'CurvePoint $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defstruct CurvePoint (:position quaternion.vector/V3) (:width Number) (:enum-source? Bool)
          :examples $ []
          :schema $ quote StructDef
        'CurveVertex $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum CurveVertex (:vertex quaternion.vector/V3 Number quaternion.vector/V3 Number Number Number)
          :examples $ []
          :schema $ quote EnumDef
        'MarkedPolylineInput $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion MarkedPolylineInput PolylineBreak (Tuple quaternion.vector/V3 Number Number)
          :examples $ []
          :schema $ quote UnionDef
        'MarkedPolylinePrevious $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defstruct MarkedPolylinePrevious (:position quaternion.vector/V3)
            :older $ Option quaternion.vector/V3
            :width Number
            :mark Number
          :examples $ []
          :schema $ quote StructDef
        'MarkedPolylineVertex $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum MarkedPolylineVertex (:vertex quaternion.vector/V3 Number quaternion.vector/V3 Number Number)
          :examples $ []
          :schema $ quote EnumDef
        'PointPosition $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion PointPosition quaternion.vector/V3 (List Number)
          :examples $ []
          :schema $ quote UnionDef
        'PolylineBreak $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum PolylineBreak (:break)
          :examples $ []
          :schema $ quote EnumDef
        'PolylineInput $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion PolylineInput PolylineBreak (Tuple quaternion.vector/V3 Number)
          :examples $ []
          :schema $ quote UnionDef
        'PolylinePrevious $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defstruct PolylinePrevious (:position quaternion.vector/V3)
            :older $ Option quaternion.vector/V3
            :width Number
          :examples $ []
          :schema $ quote StructDef
        'PolylineVertex $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum PolylineVertex (:vertex quaternion.vector/V3 Number quaternion.vector/V3 Number)
          :examples $ []
          :schema $ quote EnumDef
        'break-mark $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def break-mark (lagopus.comp.curves/PolylineBreak :break)
          :examples $ []
          :schema $ quote PolylineBreak
        'build-curve-points $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn build-curve-points (points curve-ratio)
            build-curve-vertices (normalize-curve points) curve-ratio
          :examples $ []
          :schema $ quote $ Fn (List T) Number
            -> $ List $ List CurveVertex
            :generics T
        'build-curve-vertices $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn build-curve-vertices (decoded curve-ratio)
            map
              range $ if
                <= (.len decoded) 1
                , 0 $ dec (.len decoded)
              fn (idx)
                hint-fn $ Fn Number $ -> (List CurveVertex)
                let
                    idx+1 $ inc idx
                    first-point $ .unwrap $ nth decoded idx
                    second-point $ .unwrap $ nth decoded idx+1
                    p $ :position first-point
                    q $ :position second-point
                    direction $ &v- q p
                    direction2 $ match
                      nth decoded $ inc idx+1
                      (:some next-point)
                        if (:enum-source? next-point)
                          &v- (:position next-point) q
                          , direction
                      (:none) direction
                    p-width $ :width first-point
                    q-width $ :width second-point
                  [] (lagopus.comp.curves/CurveVertex :vertex p 0 direction curve-ratio idx p-width) (lagopus.comp.curves/CurveVertex :vertex q 0 direction2 curve-ratio idx+1 q-width) (lagopus.comp.curves/CurveVertex :vertex p 1 direction2 curve-ratio idx p-width) (lagopus.comp.curves/CurveVertex :vertex q 0 direction2 curve-ratio idx+1 p-width) (lagopus.comp.curves/CurveVertex :vertex q 1 direction2 curve-ratio idx+1 q-width) (lagopus.comp.curves/CurveVertex :vertex p 1 direction curve-ratio idx p-width)
          :examples $ []
          :schema $ quote $ Fn (List CurvePoint) Number
            -> $ List $ List CurveVertex
          :tests $ [] $ %{} 'TestEntry (:name |legacy-map-and-enum-points)
            :code $ quote $ let
                p $ v3 0 0 0
                q $ v3 1 0 0
                r $ v3 1 2 0
                pq $ v3 1 0 0
                qr $ v3 0 2 0
                from-map $ {} $ :position ([] 0 0 0)
                next-map $ {} (:position q) (:width 3)
                next-enum $ CurveVertex :vertex r 4 qr 0 0 4
                vertices $ build-curve-points ([] from-map next-map next-enum) 0.5
                first-segment $ .unwrap $ nth vertices 0
              assert= 2 $ .len vertices
              assert= 6 $ .len first-segment
              assert= (CurveVertex :vertex p 0 pq 0.5 0 1)
                .unwrap $ nth first-segment 0
              assert= (CurveVertex :vertex q 0 qr 0.5 1 3)
                .unwrap $ nth first-segment 1
              assert= ([])
                build-curve-points
                  [] $ {}
                  , 0
              assert= ([])
                build-curve-vertices ([]) 0
        'build-polyline-points $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn build-polyline-points (*prev p write!)
            emit-polyline-points *prev (decode-polyline-input p) write!
          :examples $ []
          :schema $ quote $ Fn
            Ref $ Option PolylinePrevious
            , T
              Fn (List PolylineVertex) (-> Unit)
              -> Unit
              :generics T
              :features :state
          :tests $ [] $ %{} 'TestEntry (:name |segment-order-width-and-break)
            :code $ quote $ let
                previous $ ref $ assert-type None (Option PolylinePrevious)
                segments $ ref $ assert-type ([])
                  List $ List PolylineVertex
                emit $ fn (chunk)
                  hint-fn $ Fn (List PolylineVertex) (-> Unit)
                  swap! segments append chunk
                  identity &unit
                p0 $ v3 0 0 0
                p1 $ v3 10 0 0
                p2 $ v3 10 10 0
                direction $ v3 10 0 0
              build-polyline-points previous (:: :vertex p0 2) emit
              build-polyline-points previous (:: :vertex p1 3) emit
              assert=
                [] $ [] (lagopus.comp.curves/PolylineVertex :vertex p0 0 direction 2) (lagopus.comp.curves/PolylineVertex :vertex p1 0 direction 3) (lagopus.comp.curves/PolylineVertex :vertex p0 1 direction 2) (lagopus.comp.curves/PolylineVertex :vertex p1 0 direction 2) (lagopus.comp.curves/PolylineVertex :vertex p1 1 direction 3) (lagopus.comp.curves/PolylineVertex :vertex p0 1 direction 2)
                , @segments
              build-polyline-points previous (:: :break) emit
              assert= None @previous
              build-polyline-points previous (:: :vertex p2 9) emit
              assert= 1 $ count @segments
              assert=
                Some $ PolylinePrevious :position p2 :older None :width 9
                , @previous
              build-polyline-points previous break-mark emit
              assert= None @previous
              build-polyline-points previous (:: :vertex p1 6) emit
              assert= 1 $ count @segments
              assert=
                Some $ PolylinePrevious :position p1 :older None :width 6
                , @previous
            :tags $ #{} :unit
        'build-polyline-points-marked $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn build-polyline-points-marked (*prev p write!)
            emit-polyline-points-marked *prev (decode-marked-polyline-input p) write!
          :examples $ []
          :schema $ quote $ Fn
            Ref $ Option MarkedPolylinePrevious
            , T
              Fn (List MarkedPolylineVertex) (-> Unit)
              -> Unit
              :generics T
              :features :state
          :tests $ [] $ %{} 'TestEntry (:name |marked-segment-state-and-break)
            :code $ quote $ let
                previous $ ref $ assert-type None (Option MarkedPolylinePrevious)
                segments $ ref $ assert-type ([])
                  List $ List MarkedPolylineVertex
                emit $ fn (chunk)
                  hint-fn $ Fn (List MarkedPolylineVertex) (-> Unit)
                  swap! segments append chunk
                  identity &unit
                p0 $ v3 0 0 0
                p1 $ v3 10 0 0
                p2 $ v3 10 10 0
                direction $ v3 10 0 0
                direction2 $ v3 0 10 0
              build-polyline-points-marked previous (:: :vertex p0 2 4) emit
              build-polyline-points-marked previous (:: :vertex p1 3 5) emit
              build-polyline-points-marked previous (:: :vertex p2 4 6) emit
              assert=
                []
                  [] (lagopus.comp.curves/MarkedPolylineVertex :vertex p0 0 direction 2 4) (lagopus.comp.curves/MarkedPolylineVertex :vertex p1 0 direction 3 5) (lagopus.comp.curves/MarkedPolylineVertex :vertex p0 1 direction 2 4) (lagopus.comp.curves/MarkedPolylineVertex :vertex p1 0 direction 2 5) (lagopus.comp.curves/MarkedPolylineVertex :vertex p1 1 direction 3 5) (lagopus.comp.curves/MarkedPolylineVertex :vertex p0 1 direction 2 4)
                  [] (lagopus.comp.curves/MarkedPolylineVertex :vertex p1 0 direction2 2 5) (lagopus.comp.curves/MarkedPolylineVertex :vertex p2 0 direction2 4 6) (lagopus.comp.curves/MarkedPolylineVertex :vertex p1 1 direction2 2 5) (lagopus.comp.curves/MarkedPolylineVertex :vertex p2 0 direction2 2 6) (lagopus.comp.curves/MarkedPolylineVertex :vertex p2 1 direction2 4 6) (lagopus.comp.curves/MarkedPolylineVertex :vertex p1 1 direction2 2 5)
                , @segments
              assert=
                Some $ MarkedPolylinePrevious :position p2 :older None :width 2 :mark 6
                , @previous
              build-polyline-points-marked previous (:: :break) emit
              assert= None @previous
              build-polyline-points-marked previous (:: :vertex p0 2 4) emit
              build-polyline-points-marked previous break-mark emit
              assert= None @previous
              build-polyline-points-marked previous (:: :vertex p1 6 7) emit
              assert= 2 $ count @segments
              assert=
                Some $ MarkedPolylinePrevious :position p1 :older None :width 6 :mark 7
                , @previous
            :tags $ #{} :unit
        'char-x $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def char-x
            count-hex $ reverse $ concat
              [] true false true false false false false true
              [] false false true false true true false false
              [] false false false true true false true false
              [] false true false false false false true false
          :examples $ []
          :schema $ quote Number
        'char-y $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def char-y
            count-hex $ reverse $ concat
              [] true false true false false false false true
              [] false false true false true true false false
              [] false false false false true true false false
              [] false false false false true true false false
          :examples $ []
          :schema $ quote Number
        'char-z $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def char-z
            count-hex $ reverse $ concat
              [] true false true false true true false true
              [] false false false false false true false false
              [] false false false true false false false false
              [] false true true true true true true true true
          :examples $ []
          :schema $ quote Number
        'comp-axis $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-axis (options)
            let
                settings $ .unwrap-or options $ {}
                n $ decode-map-as
                  .unwrap-or (get settings :n) 20
                  , 'Number
                unit $ decode-map-as
                  .unwrap-or (get settings :unit) 20
                  , 'Number
                w $ decode-map-as
                  .unwrap-or (get settings :width) 1
                  , 'Number
              group ({})
                comp-polylines-marked $ {}
                  :shader $ inline-shader |axis
                  :writer $ fn (write!)
                    hint-fn $ Fn
                      Fn AxisStrokeInput $ -> Unit
                      -> Unit
                    &doseq
                      idx $ range
                        inc $ negate n
                        , n
                      write! $ AxisStrokePoint :vertex
                        v3 (* idx unit) 0 0
                        , w 0
                    write! break-mark
                    &doseq
                      idx $ range
                        inc $ negate n
                        , n
                      write! $ AxisStrokePoint :vertex
                        v3 0 (* idx unit) 0
                        , w 1
                    write! break-mark
                    &doseq
                      idx $ range
                        inc $ negate n
                        , n
                      write! $ AxisStrokePoint :vertex
                        v3 0 0 $ * idx unit
                        , w 2
                    write! break-mark
          :examples $ []
          :schema $ quote $ Fn
            Option $ Map Tag Dynamic
            -> JsObject
            :features :io :state
            :open :decode
        'comp-curves $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-curves (options)
            let
                curves $ map
                  decode-map-as
                    match
                      present-option $ get options :curves
                      (:some value) value
                      (:none) ([])
                    List $ List Dynamic
                  , normalize-curve
              object $ {}
                :shader $ match
                  present-option $ get options :shader
                  (:some value) value
                  (:none) wgsl-curves
                :topology $ match
                  present-option $ get options :topology
                  (:some value) value
                  (:none) :triangle-list
                :attrs-list $ [] (:: :float32x3 :position) (:: :uint32 :brush) (:: :float32x3 :direction) (:: :float32 :curve_ratio) (:: :uint32 :color_index) (:: :float32 :width)
                :data $ let
                    size $ .len curves
                  map-indexed curves $ fn (idx c)
                    hint-fn $ Fn Number (List CurvePoint)
                      -> $ List $ List CurveVertex
                    build-curve-vertices c $ / idx size
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (-> JsObject) (:features :io) (:open :decode)
        'comp-polylines $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-polylines (options)
            let
                chunk-writer! $ get options :writer
              object-writer-with
                .merge
                  {}
                    :shader $ match
                      present-option $ get options :shader
                      (:some value) value
                      (:none) wgsl-polylines
                    :topology $ match
                      present-option $ get options :topology
                      (:some value) value
                      (:none) :triangle-list
                    :attrs-list $ [] (:: :float32x3 :position) (:: :uint32 :brush) (:: :float32x3 :direction) (:: :float32 :width)
                  select-keys options $ [] :get-params :compute-options
                fn (write!)
                  hint-fn $ Fn
                    Fn (List PolylineVertex) (-> Unit)
                    -> Unit
                  let
                      *prev $ ref $ assert-type None (Option PolylinePrevious)
                      collect! $ fn (p)
                        hint-fn $ Fn Dynamic $ -> Unit
                        if (list? p)
                          &doseq (x p)
                            emit-polyline-points *prev (decode-polyline-input x) write!
                          emit-polyline-points *prev (decode-polyline-input p) write!
                        , &unit
                    match (present-option chunk-writer!)
                      (:none) (eprintln "|expected polylines writer")
                      (:some writer)
                        if (fn? writer) (writer collect!) (raise "|Expected polylines writer function")
                  , &unit
                , polylines-attribute
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (-> JsObject) (:features :io :state) (:open :decode)
        'comp-polylines-marked $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-polylines-marked (options)
            let
                chunk-writer! $ get options :writer
              object-writer-with
                .merge
                  {}
                    :shader $ match
                      present-option $ get options :shader
                      (:some value) value
                      (:none) wgsl-polylines-marked
                    :topology $ match
                      present-option $ get options :topology
                      (:some value) value
                      (:none) :triangle-list
                    :attrs-list $ [] (:: :float32x3 :position) (:: :uint32 :brush) (:: :float32x3 :direction) (:: :float32 :width) (:: :float32 :mark)
                  select-keys options $ [] :get-params :compute-options
                fn (write!)
                  hint-fn $ Fn
                    Fn (List MarkedPolylineVertex) (-> Unit)
                    -> Unit
                  let
                      *prev $ ref $ assert-type None (Option MarkedPolylinePrevious)
                      collect! $ fn (p)
                        hint-fn $ Fn Dynamic $ -> Unit
                        if (list? p)
                          &doseq (x p)
                            emit-polyline-points-marked *prev (decode-marked-polyline-input x) write!
                          emit-polyline-points-marked *prev (decode-marked-polyline-input p) write!
                        , &unit
                    match (present-option chunk-writer!)
                      (:none) (eprintln "|expected polylines writer")
                      (:some writer)
                        if (fn? writer) (writer collect!) (raise "|Expected polylines writer function")
                  , &unit
                , polylines-marked-attribute
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (-> JsObject) (:features :io :state) (:open :decode)
        'count-hex $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn count-hex (xs)
            -> xs
              map-indexed $ fn (idx v)
                hint-fn $ Fn Number Bool $ -> Number
                * (if v 1 0) (pow 2 idx)
              reduce 0 &+
          :examples $ []
          :schema $ quote $ Fn (List Bool) (-> Number)
        'curve-position $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn curve-position (point)
            point-v3 $ .unwrap $ if (enum? point) (nth point 1)
              get
                decode-map-as point $ Map Tag Dynamic
                , :position
          :examples $ []
          :schema $ quote $ Fn T (-> quaternion.vector/V3) (:generics T) (:open :decode)
        'curve-width $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn curve-width (point)
            match
              if (enum? point) (nth point 2)
                get
                  decode-map-as point $ Map Tag Dynamic
                  , :width
              (:none) 1
              (:some width)
                decode-map-as
                  if (nil? width) 1 width
                  , Number
          :examples $ []
          :schema $ quote $ Fn T (-> Number) (:generics T) (:open :decode)
        'decode-marked-polyline-input $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn decode-marked-polyline-input (raw)
            if (enum? raw)
              match raw
                (:break) break-mark
                (:vertex position-raw width-raw mark-raw)
                  [] (point-v3 position-raw) (decode-map-as width-raw 'Number) (decode-map-as mark-raw 'Number)
                _ $ raise "|Expected polyline vertex or break Enum"
              raise "|Expected polyline vertex or break Enum"
          :examples $ []
          :schema $ quote $ Fn T (-> MarkedPolylineInput) (:generics T) (:open :decode)
        'decode-polyline-input $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn decode-polyline-input (raw)
            if (enum? raw)
              match raw
                (:break) break-mark
                (:vertex position-raw width-raw)
                  [] (point-v3 position-raw) (decode-map-as width-raw 'Number)
                _ $ raise "|Expected polyline vertex or break Enum"
              raise "|Expected polyline vertex or break Enum"
          :examples $ []
          :schema $ quote $ Fn T (-> PolylineInput) (:generics T) (:open :decode)
        'emit-polyline-points $ %{} 'CodeEntry (:doc "|Emit geometry from a decoded point or break.")
          :code $ quote $ defn emit-polyline-points (*prev p write!)
            match p
              (PolylineBreak _) (reset! *prev None)
              (Tuple vertex)
                let[] (position width) vertex $ match @*prev
                  (:none)
                    reset! *prev $ Some $ PolylinePrevious :position position :older None :width width
                  (:some prev)
                    let
                        older $ :older prev
                        q $ :position prev
                        q2 position
                        p-width $ :width prev
                        q-width width
                        ; keep original segment width propagation
                        direction2 $ &v- q2 q
                        direction $ match older
                          (:none) direction2
                          (:some point) (&v- q point)
                      reset! *prev $ Some $ PolylinePrevious :position position :older older :width p-width
                      write! $ [] (lagopus.comp.curves/PolylineVertex :vertex q 0 direction p-width) (lagopus.comp.curves/PolylineVertex :vertex q2 0 direction2 q-width) (lagopus.comp.curves/PolylineVertex :vertex q 1 direction2 p-width) (lagopus.comp.curves/PolylineVertex :vertex q2 0 direction2 p-width) (lagopus.comp.curves/PolylineVertex :vertex q2 1 direction2 q-width) (lagopus.comp.curves/PolylineVertex :vertex q 1 direction p-width)
            identity &unit
          :examples $ []
          :schema $ quote $ Fn
            Ref $ Option PolylinePrevious
            , PolylineInput
              Fn (List PolylineVertex) (-> Unit)
              -> Unit
              :features :state
        'emit-polyline-points-marked $ %{} 'CodeEntry (:doc "|Emit geometry from a decoded point or break.")
          :code $ quote $ defn emit-polyline-points-marked (*prev p write!)
            match p
              (PolylineBreak _) (reset! *prev None)
              (Tuple vertex)
                let[] (position width mark) vertex $ match @*prev
                  (:none)
                    reset! *prev $ Some $ MarkedPolylinePrevious :position position :older None :width width :mark mark
                  (:some prev)
                    let
                        older $ :older prev
                        q $ :position prev
                        q2 position
                        p-width $ :width prev
                        q-width width
                        prev-mark $ :mark prev
                        direction2 $ &v- q2 q
                        direction $ match older
                          (:none) direction2
                          (:some point) (&v- q point)
                      reset! *prev $ Some $ MarkedPolylinePrevious :position position :older older :width p-width :mark mark
                      write! $ [] (lagopus.comp.curves/MarkedPolylineVertex :vertex q 0 direction p-width prev-mark) (lagopus.comp.curves/MarkedPolylineVertex :vertex q2 0 direction2 q-width mark) (lagopus.comp.curves/MarkedPolylineVertex :vertex q 1 direction2 p-width prev-mark) (lagopus.comp.curves/MarkedPolylineVertex :vertex q2 0 direction2 p-width mark) (lagopus.comp.curves/MarkedPolylineVertex :vertex q2 1 direction2 q-width mark) (lagopus.comp.curves/MarkedPolylineVertex :vertex q 1 direction p-width prev-mark)
            identity &unit
          :examples $ []
          :schema $ quote $ Fn
            Ref $ Option MarkedPolylinePrevious
            , MarkedPolylineInput
              Fn (List MarkedPolylineVertex) (-> Unit)
              -> Unit
              :features :state
        'normalize-curve $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn normalize-curve (points)
            if
              <= (.len points) 1
              []
              .map points read-curve-point
          :examples $ []
          :schema $ quote $ Fn (List T)
            -> $ List CurvePoint
            :generics T
        'point-v3 $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn point-v3 (point)
            if (list? point)
              position->v3 $ decode-map-as point $ List Number
              position->v3 $ lagopus.math/require-v3 point
          :examples $ []
          :schema $ quote $ Fn T (-> quaternion.vector/V3) (:generics T) (:open :decode)
          :tests $ [] $ %{} 'TestEntry (:name |checks-legacy-coordinate-lists)
            :code $ quote $ do
              assert= (v3 1 2 3)
                point-v3 $ [] 1 2 3 4
              assert= (v3 1 2 3)
                point-v3 $ v3 1 2 3
              assert= :rejected $ try
                do
                  point-v3 $ [] 1 2 3 |bad
                  , :accepted
                fn (_) :rejected
            :tags $ #{} :unit
        'polylines-attribute $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn polylines-attribute (vertex idx)
            match vertex $
              :vertex position brush direction width
              match idx (0 position) (1 brush) (2 direction) (3 width)
                _ $ raise "|Invalid polyline attribute index"
          :examples $ []
          :schema $ quote $ Fn PolylineVertex Number (-> lagopus.alias/VertexAttribute)
          :tests $ [] $ %{} 'TestEntry (:name |keeps-position-and-direction-buffer-slots)
            :code $ quote $ let
                position $ v3 1 2 3
                direction $ v3 4 5 6
                plain $ PolylineVertex :vertex position 7 direction 8
                marked $ MarkedPolylineVertex :vertex position 7 direction 8 9
              assert= position $ polylines-attribute plain 0
              assert= direction $ polylines-attribute plain 2
              assert= position $ polylines-marked-attribute marked 0
              assert= direction $ polylines-marked-attribute marked 2
              assert= 9 $ polylines-marked-attribute marked 4
            :tags $ #{} :unit
        'polylines-marked-attribute $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn polylines-marked-attribute (vertex idx)
            match vertex $
              :vertex position brush direction width mark
              match idx (0 position) (1 brush) (2 direction) (3 width) (4 mark)
                _ $ raise "|Invalid polyline attribute index"
          :examples $ []
          :schema $ quote $ Fn MarkedPolylineVertex Number (-> lagopus.alias/VertexAttribute)
        'position->v3 $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn position->v3 (position)
            match position
              (V3 point) point
              (List values)
                v3
                  .unwrap $ nth values 0
                  .unwrap $ nth values 1
                  .unwrap $ nth values 2
          :examples $ []
          :schema $ quote $ Fn PointPosition (-> quaternion.vector/V3)
        'read-curve-point $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn read-curve-point (raw)
            CurvePoint :position (curve-position raw) :width (curve-width raw) :enum-source? $ enum? raw
          :examples $ []
          :schema $ quote $ Fn T (-> CurvePoint) (:generics T) (:open :decode)
        'wgsl-curves $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-curves (inline-shader |curves)
          :examples $ []
          :schema $ quote String
        'wgsl-polylines $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-polylines (inline-shader |polylines)
          :examples $ []
          :schema $ quote String
        'wgsl-polylines-marked $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-polylines-marked (inline-shader |polylines-marked)
          :examples $ []
          :schema $ quote String
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.comp.curves
          :require
            lagopus.config :refer $ inline-shader
            lagopus.alias :refer $ object group object-writer-with present-option
            quaternion.vector :refer $ &v+ v-cross v-scale v-dot &v- v3
            lagopus.comp.stitch :refer $ comp-stitch
    'lagopus.comp.image $ %{} 'FileEntry
      :defs $ {}
        'comp-image-demo $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-image-demo (textures-dict)
            object $ {} (:label :image) (:shader wgsl-image)
              :topology $ do :line-strip :triangle-list
              :attrs-list $ []
                {} (:field :position) (:format |float32x3)
                {} (:field :uv) (:format |float32x2)
              :data $ []
                []
                  :: :vertex ([] 0 0 0) ([] 0 0)
                  :: :vertex ([] 100 0 0) ([] 1 0)
                  :: :vertex ([] 100 100 0) ([] 1 1)
                []
                  :: :vertex ([] 100 100 0) ([] 1 1)
                  :: :vertex ([] 0 100 0) ([] 0 1)
                  :: :vertex ([] 0 0 0) ([] 0 0)
              :textures $ [] $ .unwrap (get textures-dict :tiye)
          :examples $ []
          :schema $ quote $ Fn (Map Tag lagopus.gpu/Texture) (-> JsObject) (:features :io) (:open :decode)
        'comp-kaleidoscope $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-kaleidoscope (textures-dict)
            object $ {} (:label :image) (:shader wgsl-kaleidoscope)
              :topology $ do :line-strip :triangle-list
              :attrs-list $ []
                {} (:field :position) (:format |float32x3)
                {} (:field :uv) (:format |float32x2)
              :data $ []
                []
                  :: :vertex ([] 0 0 0) ([] 0 0)
                  :: :vertex ([] 100 0 0) ([] 1 0)
                  :: :vertex ([] 100 100 0) ([] 1 1)
                []
                  :: :vertex ([] 100 100 0) ([] 1 1)
                  :: :vertex ([] 0 100 0) ([] 0 1)
                  :: :vertex ([] 0 0 0) ([] 0 0)
              :textures $ [] $ .unwrap (get textures-dict :tiye)
          :examples $ []
          :schema $ quote $ Fn (Map Tag lagopus.gpu/Texture) (-> JsObject) (:features :io) (:open :decode)
        'wgsl-image $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-image (inline-shader |image)
          :examples $ []
          :schema $ quote String
        'wgsl-kaleidoscope $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-kaleidoscope (inline-shader |kaleidoscope)
          :examples $ []
          :schema $ quote String
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.comp.image
          :require
            lagopus.alias :refer $ group object
            lagopus.comp.button :refer $ comp-button comp-slider comp-drag-point
            quaternion.vector :refer $ v+ v3
            lagopus.cursor :refer $ >>
            |@calcit/std :refer $ rand-shift rand
            lagopus.config :refer $ inline-shader
    'lagopus.comp.plate $ %{} 'FileEntry
      :defs $ {}
        'calc-ratio $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn calc-ratio (p)
            let
                x $ .unwrap $ nth p 0
                y $ .unwrap $ nth p 1
                px $ + x $ * 0.5 y
                py $ * 0.5 sqrt-3 y
                radian $ browser/atan2 py px
              * 0.5 $ * sqrt-3 $ cos
                - radian $ / &PI 6
          :examples $ []
          :schema $ quote $ Fn (List Number) (-> Number)
        'comp-plate $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-plate (options)
            let
                base $ lagopus.math/require-v3 $ match
                  present-option $ get options :position
                  (:some value) value
                  (:none) (v3 0 0 0)
                x-direction $ lagopus.math/require-v3 $ match
                  present-option $ get options :x-direction
                  (:some value) value
                  (:none) (v3 1 0 0)
                y-direction $ lagopus.math/require-v3 $ match
                  present-option $ get options :y-direction
                  (:some value) value
                  (:none) (v3 0 1 0)
                radius $ decode-map-as
                  match
                    present-option $ get options :radius
                    (:some value) value
                    (:none) 80
                  , 'Number
                iteration $ decode-map-as
                  match
                    present-option $ get options :iteration
                    (:some value) value
                    (:none) 4
                  , 'Number
                color $ decode-map-as
                  match
                    present-option $ get options :color
                    (:some value) value
                    (:none) ([] 0.6 0.8 0.76)
                  List Number
                *counter $ ref 0
                r-unit $ / radius iteration
                transformer $ match
                  present-option $ get options :transformer
                  (:some value) value
                  (:none) identity
                chromatism $ decode-map-as
                  match
                    present-option $ get options :chromatism
                    (:some value) value
                    (:none) 0.1
                  , 'Number
              object $ {}
                :shader $ match
                  present-option $ get options :shader
                  (:some value) value
                  (:none) wgsl-plate
                :topology $ match
                  present-option $ get options :topology
                  (:some value) value
                  (:none) :triangle-list
                :attrs-list $ [] (:: :float32x3 :position) (:: :uint32 :idx)
                :data $ map (range 6)
                  fn (section-idx)
                    hint-fn $ Fn Number $ ->
                      List $ List $ List lagopus.alias/IndexedMesh
                    let
                        angle $ * section-idx $ / &PI 3
                        angle-next $ * (inc section-idx) (/ &PI 3)
                        unit-x $ v-scale
                          &v+
                            v-scale x-direction $ cos angle
                            v-scale y-direction $ sin angle
                          , r-unit
                        unit-y $ v-scale
                          &v+
                            v-scale x-direction $ cos angle-next
                            v-scale y-direction $ sin angle-next
                          , r-unit
                        point $ fn (p)
                          hint-fn $ Fn (List Number) (-> quaternion.vector/V3)
                          let
                              ratio $ calc-ratio p
                            &v+ base $ if (fn? transformer)
                              lagopus.math/require-v3 $ transformer $ &v+
                                v-scale unit-x $ * ratio $ .unwrap (nth p 0)
                                v-scale unit-y $ * ratio $ .unwrap (nth p 1)
                              raise |Expected-plate-transformer-function
                      map (range iteration)
                        fn (idx)
                          hint-fn $ Fn Number $ ->
                            List $ List lagopus.alias/IndexedMesh
                          map
                            range $ - iteration idx
                            fn (j)
                              hint-fn $ Fn Number $ -> (List lagopus.alias/IndexedMesh)
                              let
                                  c @*counter
                                  c1 $ inc c
                                  ps0 $ point $ [] idx j
                                  ps1 $ point $ [] (inc idx) j
                                  ps2 $ point $ [] idx (inc j)
                                  ps3 $ point $ [] (inc idx) (inc j)
                                swap! *counter + 2
                                [] (lagopus.alias/IndexedVertex :vertex ps0 c) (lagopus.alias/IndexedVertex :vertex ps1 c) (lagopus.alias/IndexedVertex :vertex ps2 c)
                                  if
                                    < (+ idx j) (dec iteration)
                                    [] (lagopus.alias/IndexedVertex :vertex ps3 c1) (lagopus.alias/IndexedVertex :vertex ps1 c1) (lagopus.alias/IndexedVertex :vertex ps2 c1)
                                    []
                :get-params $ fn ()
                  hint-fn $ Fn (-> JsObject) (:features :js-ffi)
                  calcit.js/js-array & $ .append color chromatism
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (-> JsObject) (:features :io :js-ffi) (:open :decode)
        'sqrt-3 $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def sqrt-3 (sqrt 3)
          :examples $ []
          :schema $ quote Number
        'wgsl-plate $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-plate (inline-shader |plate)
          :examples $ []
          :schema $ quote String
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.comp.plate
          :require
            lagopus.config :refer $ inline-shader
            lagopus.alias :refer $ object present-option
            quaternion.vector :refer $ &v+ v-cross v-scale v-dot &v- v-length v3 v+
            lagopus.browser :as browser
    'lagopus.comp.sphere $ %{} 'FileEntry
      :defs $ {}
        'build-sphere-triangles $ %{} 'CodeEntry
          :doc "|based on knowledge from https://www.danielsieger.com/blog/2021/03/27/generating-spheres.html"
          :code $ quote $ defn build-sphere-triangles (base radius depth *counter p0 p1 p2)
            if (<= depth 0)
              let
                  idx $ deref *counter
                swap! *counter inc
                []
                  lagopus.alias/IndexedVertex :vertex
                    &v+ base $ v-scale p0 radius
                    , idx
                  lagopus.alias/IndexedVertex :vertex
                    &v+ base $ v-scale p1 radius
                    , idx
                  lagopus.alias/IndexedVertex :vertex
                    &v+ base $ v-scale p2 radius
                    , idx
              let
                  p01 $ pick-radian-middle p0 p1
                  p02 $ pick-radian-middle p0 p2
                  p12 $ pick-radian-middle p1 p2
                []
                  build-sphere-triangles base radius (dec depth) *counter p0 p01 p02
                  build-sphere-triangles base radius (dec depth) *counter p1 p01 p12
                  build-sphere-triangles base radius (dec depth) *counter p2 p02 p12
                  build-sphere-triangles base radius (dec depth) *counter p01 p12 p02
          :examples $ []
          :schema $ quote $ Fn quaternion.vector/V3 Number Number (Ref Number) quaternion.vector/V3 quaternion.vector/V3 quaternion.vector/V3
            -> $ List lagopus.alias/IndexedMesh
            :features :state
          :tests $ [] $ %{} 'TestEntry (:name |preserves-packed-position-and-index-order)
            :code $ quote $ let
                counter $ ref 0
                base $ v3 0 0 0
                x $ v3 1 0 0
                y $ v3 0 1 0
                z $ v3 0 0 1
                triangle $ build-sphere-triangles base 2 0 counter x y z
                subdivided $ build-sphere-triangles base 2 1 counter x y z
                positions $ ref $ assert-type ([]) (List Number)
                indices $ ref $ assert-type ([]) (List Number)
              lagopus.alias/collect-from-records! triangle :position 0 $ fn (n)
                hint-fn $ Fn Number $ -> Unit
                swap! positions append n
                , &unit
              lagopus.alias/collect-from-records! subdivided :idx 1 $ fn (n)
                hint-fn $ Fn Number $ -> Unit
                swap! indices append n
                , &unit
              assert=
                [] 2 0 0 0 2 0 0 0 2
                , @positions
              assert=
                [] 1 1 1 2 2 2 3 3 3 4 4 4
                , @indices
              assert= 5 @counter
        'comp-sphere $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-sphere (options)
            let
                base $ lagopus.math/require-v3 $ match
                  present-option $ get options :position
                  (:some value) value
                  (:none) (v3 0 0 0)
                radius $ decode-map-as
                  match
                    present-option $ get options :radius
                    (:some value) value
                    (:none) 40
                  , 'Number
                iteration $ decode-map-as
                  match
                    present-option $ get options :iteration
                    (:some value) value
                    (:none) 2
                  , 'Number
                color $ decode-map-as
                  match
                    present-option $ get options :color
                    (:some value) value
                    (:none) ([] 0.6 0.8 0.76)
                  List Number
                *counter $ ref 0
              object $ {}
                :shader $ match
                  present-option $ get options :shader
                  (:some value) value
                  (:none) wgsl-sphere
                :topology $ match
                  present-option $ get options :topology
                  (:some value) value
                  (:none) :triangle-list
                :attrs-list $ [] (:: :float32x3 :position) (:: :uint32 :idx)
                :data $ map unit-triangles $ fn (xs)
                  hint-fn $ Fn (List quaternion.vector/V3)
                    -> $ List lagopus.alias/IndexedMesh
                  build-sphere-triangles base radius iteration *counter
                    .unwrap $ nth xs 0
                    .unwrap $ nth xs 1
                    .unwrap $ nth xs 2
                :get-params $ fn ()
                  hint-fn $ Fn (-> JsObject) (:features :js-ffi)
                  calcit.js/js-array & $ .append color 1
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (-> JsObject) (:features :io :js-ffi :state)
        'pick-radian-middle $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn pick-radian-middle (p0 p1)
            let
                p-mid $ v-scale (&v+ p0 p1) 0.5
                l $ v-length p-mid
                ratio $ &/ 1 l
                p-mid-unit $ v-scale p-mid ratio
              , p-mid-unit
          :examples $ []
          :schema $ quote $ Fn quaternion.vector/V3 quaternion.vector/V3 (-> quaternion.vector/V3)
        'unit-triangles $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def unit-triangles
            []
              [] (v3 1 0 0) (v3 0 1 0) (v3 0 0 1)
              [] (v3 1 0 0) (v3 0 1 0) (v3 0 0 -1)
              [] (v3 1 0 0) (v3 0 -1 0) (v3 0 0 1)
              [] (v3 1 0 0) (v3 0 -1 0) (v3 0 0 -1)
              [] (v3 -1 0 0) (v3 0 1 0) (v3 0 0 1)
              [] (v3 -1 0 0) (v3 0 1 0) (v3 0 0 -1)
              [] (v3 -1 0 0) (v3 0 -1 0) (v3 0 0 1)
              [] (v3 -1 0 0) (v3 0 -1 0) (v3 0 0 -1)
          :examples $ []
          :schema $ quote $ List (List quaternion.vector/V3)
        'wgsl-sphere $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-sphere (inline-shader |sphere)
          :examples $ []
          :schema $ quote String
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.comp.sphere
          :require
            lagopus.config :refer $ inline-shader
            lagopus.alias :refer $ object present-option
            quaternion.vector :refer $ &v+ v-cross v-scale v-dot &v- v-length v3
    'lagopus.comp.spots $ %{} 'FileEntry
      :defs $ {}
        'BubbleVertex $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defstruct BubbleVertex
            :position $ List Number
            :arm $ List Number
            :radian Number
          :examples $ []
          :schema $ quote StructDef
        'SpotVertex $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum SpotVertex (:vertex lagopus.alias/VertexAttribute lagopus.alias/VertexAttribute Number Number Number Number Number)
          :examples $ []
          :schema $ quote EnumDef
        'bubble-attribute $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn bubble-attribute (vertex idx)
            match idx
              0 $ :position vertex
              1 $ :arm vertex
              2 $ :radian vertex
              _ $ raise "|Invalid bubble attribute index"
          :examples $ []
          :schema $ quote $ Fn BubbleVertex Number (-> lagopus.alias/VertexAttribute)
          :tests $ []
            %{} 'TestEntry (:name |packs-position-arm-and-angle-in-buffer-order)
              :code $ quote $ let
                  vertex $ bubble-vertex ([] 4 5 6) 2 0
                assert= ([] 4 5 6)
                  match (bubble-attribute vertex 0)
                    (List xs) xs
                    _ $ raise "|Expected position components"
                assert= ([] 2 0)
                  match (bubble-attribute vertex 1)
                    (List xs) xs
                    _ $ raise "|Expected arm components"
                assert= 0 $ match (bubble-attribute vertex 2)
                  (Number angle) angle
                  _ $ raise "|Expected numeric angle"
            %{} 'TestEntry (:name |packs-arm-and-angle-at-one-sixth-pi)
              :code $ quote $ let
                  radian $ / &PI 6
                  vertex $ bubble-vertex ([] 4 5 6) 2 radian
                  arm $ match (bubble-attribute vertex 1)
                    (List components) components
                    _ $ raise "|Expected arm components"
                assert= 2 $ .len arm
                assert= true $ <
                  abs $ -
                    .unwrap $ nth arm 0
                    sqrt 3
                  , 0.000000001
                assert= true $ <
                  abs $ -
                    .unwrap $ nth arm 1
                    , 1
                  , 0.000000001
                assert= radian $ match (bubble-attribute vertex 2)
                  (Number angle) angle
                  _ $ raise "|Expected numeric angle"
        'bubble-vertex $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn bubble-vertex (position radius radian)
            BubbleVertex :position position :radian radian :arm $ []
              * radius $ cos radian
              * radius $ sin radian
          :examples $ []
          :schema $ quote $ Fn (List Number) Number Number (-> BubbleVertex)
        'comp-bubbles $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-bubbles (options)
            let
                bubbles $ decode-map-as
                  match
                    present-option $ get options :bubbles
                    (:some value) value
                    (:none)
                      [] $ [] 0 0 0 100
                  List $ List Number
              lagopus.alias/object-writer-with
                {} (:shader wgsl-bubbles) (:topology :line-list)
                  :attrs-list $ [] (:: :float32x3 :position) (:: :float32x2 :arm) (:: :float32 :radian)
                fn (write!)
                  hint-fn $ Fn
                    Fn (List BubbleVertex) (-> Unit)
                    -> Unit
                  &doseq (info bubbles)
                    let
                        position $ take info 3
                        radius $ .unwrap $ nth info 3
                        size $ ceil $ + 20
                          * 8 $ sqrt radius
                        step $ / (* 2 &PI) size
                      &doseq
                        idx $ range size
                        write! $ []
                          bubble-vertex position radius $ * step idx
                          bubble-vertex position radius $ * step $ inc idx
                  , &unit
                , bubble-attribute
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (-> JsObject) (:features :io) (:open :decode)
        'comp-spots $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-spots (options)
            let
                points $ map
                  decode-map-as
                    match
                      present-option $ get options :points
                      (:some value) value
                      (:none) ([])
                    List Dynamic
                  , lagopus.alias/decode-vertex-attribute
                color $ lagopus.alias/decode-vertex-attribute $ match
                  present-option $ get options :color
                  (:some value) value
                  (:none) ([] 0.8 0.8 1)
                radius $ decode-map-as
                  match
                    present-option $ get options :radius
                    (:some value) value
                    (:none) 12
                  , 'Number
                shift $ decode-map-as
                  match
                    present-option $ get options :shift
                    (:some value) value
                    (:none) 40
                  , 'Number
                vertex-count $ &max 3 $ decode-map-as
                  match
                    present-option $ get options :vertex-count
                    (:some value) value
                    (:none) 8
                  , 'Number
              object $ {}
                :shader $ match
                  present-option $ get options :shader
                  (:some value) value
                  (:none) wgsl-spots
                :topology $ match
                  present-option $ get options :topology
                  (:some value) value
                  (:none) :triangle-list
                :attrs-list $ [] (:: :float32x3 :base) (:: :float32x3 :color) (:: :float32 :radius) (:: :uint32 :vertex-count) (:: :uint32 :angle-idx) (:: :float32 :shift) (:: :uint32 :spot-idx)
                :data $ map-indexed points $ fn (spot-idx base)
                  hint-fn $ Fn Number lagopus.alias/VertexAttribute $ ->
                    List $ List SpotVertex
                  map
                    range $ - vertex-count 2
                    fn (angle-idx)
                      hint-fn $ Fn Number $ -> (List SpotVertex)
                      []
                        lagopus.comp.spots/SpotVertex :vertex base color radius vertex-count 0 shift spot-idx
                        lagopus.comp.spots/SpotVertex :vertex base color radius vertex-count (+ 1 angle-idx) shift spot-idx
                        lagopus.comp.spots/SpotVertex :vertex base color radius vertex-count (+ 2 angle-idx) shift spot-idx
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (-> JsObject) (:features :io) (:open :decode)
        'wgsl-bubbles $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-bubbles (inline-shader |bubbles)
          :examples $ []
          :schema $ quote String
        'wgsl-spots $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-spots (inline-shader |spots)
          :examples $ []
          :schema $ quote String
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.comp.spots
          :require
            lagopus.config :refer $ inline-shader
            lagopus.alias :refer $ object present-option
            quaternion.vector :refer $ &v+ v+ v-cross v-scale v-dot &v- v3
            quaternion.complex :refer $ complex
    'lagopus.comp.stitch $ %{} 'FileEntry
      :defs $ {}
        'StitchField $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion StitchField Number quaternion.vector/V3
          :examples $ []
          :schema $ quote UnionDef
        'comp-stitch $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-stitch (props)
            let
                chars $ decode-map-as
                  match
                    present-option $ get props :chars
                    (:some value) value
                    (:none) ([] 0x1111)
                  List Number
                position $ lagopus.math/require-v3 $ match
                  present-option $ get props :position
                  (:some value) value
                  (:none) (v3 0 0 0)
                size $ decode-map-as
                  match
                    present-option $ get props :size
                    (:some value) value
                    (:none) 24
                  , 'Number
                gap 4
                s0 $ * 0.1 size
              group ({})
                object $ .merge
                  {} (:topology :triangle-list)
                    :shader $ inline-shader |stitch-bg
                    :attrs-list $ [] (:: :float32x3 :base) (:: :float32x3 :position)
                    :data $ map-indexed chars $ fn (idx c)
                      hint-fn $ Fn Number Number $ ->
                        List $ Map Tag quaternion.vector/V3
                      ->
                        [] (v3 0 0 0) (v3 1 0 0) (v3 1 -1 0) (v3 0 0 0) (v3 1 -1 0) (v3 0 -1 0)
                        map $ fn (x)
                          hint-fn $ Fn quaternion.vector/V3 $ -> (Map Tag quaternion.vector/V3)
                          {} (:base position)
                            :position $ &v+ (v-scale x size)
                              v-scale
                                v3 (+ size gap) 0 0
                                , idx
                  select-keys props $ [] :hit-region
                object $ {} (:topology :triangle-list)
                  :shader $ inline-shader |stitch-line
                  :attrs-list $ [] (:: :float32x3 :base) (:: :float32x3 :position) (:: :uint32 :value)
                  :data $ map-indexed chars $ fn (idx c)
                    hint-fn $ Fn Number Number $ ->
                      List $ Map Tag StitchField
                    let
                        pattern $ stitch-pattern c
                      map stitch-strokes $ fn (info)
                        hint-fn $ Fn (Map Tag StitchField)
                          -> $ Map Tag StitchField
                        let
                            x $ lagopus.math/require-v3 $ .unwrap (get info :position)
                            data-idx $ decode-map-as
                              .unwrap $ get info :data
                              , 'Number
                          {} (:base position)
                            :position $ &v+ (v-scale x s0)
                              v-scale
                                v3 (+ size gap) 0 0
                                , idx
                            :value $ if
                              = |1 $ .unwrap $ get pattern data-idx
                              , 1 0
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (-> JsObject) (:features :io) (:open :decode)
        'stitch-strokes $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def stitch-strokes
            let
                shift 0.2
              -> (range 4)
                mapcat $ fn (i)
                  -> (range 4)
                    mapcat $ fn (j)
                      let
                          base $ v3
                            + 1 $ * j 2
                            - (* i -2) 1
                            , shift
                          base-bottom-right $ &v+ base $ v3 2 -2 0
                          base-top-right $ &v+ base $ v3 2 0 0
                          base-bottom-left $ &v+ base $ v3 0 -2 0
                          base-idx $ * 2 $ + (* i 4) j
                          base-idx-next $ inc base-idx
                        []
                          {}
                            :position $ &v+ base $ v3 -0.2 0.2 0
                            :data base-idx
                          {}
                            :position $ &v+ base $ v3 0.2 0.2 0
                            :data base-idx
                          {}
                            :position $ &v+ base $ v3 -0.2 -0.2 0
                            :data base-idx
                          {}
                            :position $ &v+ base $ v3 0.2 0.2 0
                            :data base-idx
                          {}
                            :position $ &v+ base $ v3 -0.2 -0.2 0
                            :data base-idx
                          {}
                            :position $ &v+ base-bottom-right $ v3 0.2 0.2 0
                            :data base-idx
                          {}
                            :position $ &v+ base $ v3 -0.2 -0.2 0
                            :data base-idx
                          {}
                            :position $ &v+ base-bottom-right $ v3 0.2 0.2 0
                            :data base-idx
                          {}
                            :position $ &v+ base-bottom-right $ v3 -0.2 -0.2 0
                            :data base-idx
                          {}
                            :position $ &v+ base-bottom-right $ v3 0.2 0.2 0
                            :data base-idx
                          {}
                            :position $ &v+ base-bottom-right $ v3 -0.2 -0.2 0
                            :data base-idx
                          {}
                            :position $ &v+ base-bottom-right $ v3 0.2 -0.2 0
                            :data base-idx
                          ; "|next stroke"
                          {}
                            :position $ &v+ base-top-right $ v3 -0.2 0.2 0
                            :data base-idx-next
                          {}
                            :position $ &v+ base-top-right $ v3 0.2 -0.2 0
                            :data base-idx-next
                          {}
                            :position $ &v+ base-top-right $ v3 0.2 0.2 0
                            :data base-idx-next
                          {}
                            :position $ &v+ base-top-right $ v3 -0.2 0.2 0
                            :data base-idx-next
                          {}
                            :position $ &v+ base-top-right $ v3 0.2 -0.2 0
                            :data base-idx-next
                          {}
                            :position $ &v+ base-bottom-left $ v3 -0.2 0.2 0
                            :data base-idx-next
                          {}
                            :position $ &v+ base-top-right $ v3 0.2 -0.2 0
                            :data base-idx-next
                          {}
                            :position $ &v+ base-bottom-left $ v3 0.2 -0.2 0
                            :data base-idx-next
                          {}
                            :position $ &v+ base-bottom-left $ v3 -0.2 0.2 0
                            :data base-idx-next
                          {}
                            :position $ &v+ base-bottom-left $ v3 0.2 -0.2 0
                            :data base-idx-next
                          {}
                            :position $ &v+ base-bottom-left $ v3 -0.2 0.2 0
                            :data base-idx-next
                          {}
                            :position $ &v+ base-bottom-left $ v3 -0.2 -0.2 0
                            :data base-idx-next
          :examples $ []
          :schema $ quote $ List (Map Tag StitchField)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.comp.stitch
          :require
            lagopus.config :refer $ inline-shader
            lagopus.alias :refer $ group object present-option
            quaternion.vector :refer $ &v+ v-cross v-scale v-dot &v- v3
            lagopus.browser :refer $ stitch-pattern
    'lagopus.config $ %{} 'FileEntry
      :defs $ {}
        'ClearColor $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum ClearColor (:rgba Number Number Number Number)
          :examples $ []
          :schema $ quote EnumDef
        'bg-color $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def bg-color
            match (get-env |bg-color)
              (:some value) (parse-bg-color value)
              (:none) None
          :examples $ []
          :schema $ quote $ Option ClearColor
        'bloom? $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def bloom?
            match (get-env |bloom)
              (:some value) (= value |true)
              (:none) false
          :examples $ []
          :schema $ quote Bool
        'dev? $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def dev?
            match (get-env |mode)
              (:some value) (= value |dev)
              (:none) false
          :examples $ []
          :schema $ quote Bool
        'inline-shader $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defmacro inline-shader (name)
            let
                shader $ if (blank? calcit-dirname) (str |shaders/ name |.wgsl)
                  let
                      dir $ if (.ends-with? calcit-dirname |/) calcit-dirname $ str calcit-dirname |/
                    str dir |shaders/ name |.wgsl
              read-file shader
          :examples $ []
          :schema $ quote $ Macro (Expr String)
            -> $ Expr String
            :capabilities :fs-read
        'mobile-info $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def mobile-info (browser/read-mobile-info!)
          :examples $ []
          :schema $ quote browser/MobileInfo
        'parse-bg-color $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn parse-bg-color (bg)
            if (blank? bg) None $ let
                items $ map (split bg |,) browser/parse-color-channel
              Some $ lagopus.config/ClearColor :rgba
                .unwrap $ nth items 0
                .unwrap $ nth items 1
                .unwrap $ nth items 2
                .unwrap-or (nth items 3) 1
          :examples $ []
          :schema $ quote $ Fn String
            -> $ Option ClearColor
        'remote-control? $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def remote-control?
            match (get-env |remote-control)
              (:some value) true
              (:none) false
          :examples $ []
          :schema $ quote Bool
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.config
          :require
            lagopus.$meta :refer $ calcit-dirname
            lagopus.browser :as browser
    'lagopus.cursor $ %{} 'FileEntry
      :defs $ {}
        '>> $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn >> (states k)
            let
                parent-cursor $ match (get states :cursor)
                  (:some value)
                    decode-map-as value $ List Tag
                  (:none) ([])
                branch $ match (get states k)
                  (:some value)
                    decode-map-as value $ Map Tag Dynamic
                  (:none) ({})
              assoc branch :cursor $ conj parent-cursor k
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) Tag
            -> $ Map Tag Dynamic
            :open :decode
        'update-states $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn update-states (store cursor new-state)
            assoc store :states $ assoc-in
              .unwrap-or (get store :states) ({})
              cursor.append :data
              , new-state
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (List Tag) Dynamic
            -> $ Map Tag Dynamic
            :open :decode
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.cursor
    'lagopus.gpu $ %{} 'FileEntry
      :defs $ {}
        'Bitmap $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait Bitmap (:width 'Number) (:height 'Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'Blob $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait Blob (:size 'Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'Context $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait Context (:device 'lagopus.gpu/Device)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'Device $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait Device (:label 'String)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'Response $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait Response
            .blob $ Fn lagopus.gpu/Response (-> lagopus.gpu/Blob) (:async)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'Texture $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait Texture (:width 'Number) (:height 'Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'initialize-device! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn initialize-device! ()
            let
                initialize! $ unsafe-coerce initializeContext $ :: 'Fn
                  {}
                    :args $ []
                    :return $ :: 'JsNullish Context
                    :async true
                context $ calcit.js/js-await $ initialize!
              if (js-nullish? context) (raise "|WebGPU context initialization failed") (.-device context)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Device) (:features :js-ffi) (:async)
        'load-texture! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn load-texture! (device url)
            let
                fetch! $ unsafe-coerce js/fetch $ :: 'Fn
                  {}
                    :args $ [] 'String
                    :return Response
                    :async true
                decode! $ unsafe-coerce js/createImageBitmap $ :: 'Fn
                  {}
                    :args $ [] Blob
                    :return Bitmap
                    :async true
                upload! $ unsafe-coerce createTextureFromSource $ :: 'Fn
                  {}
                    :args $ [] Device 'JsObject
                    :return Texture
                response $ calcit.js/js-await $ fetch! url
                blob $ calcit.js/js-await $ response .blob
                bitmap $ calcit.js/js-await $ decode! blob
              upload! device $ js-object (:source bitmap)
                :w $ .-width bitmap
                :h $ .-height bitmap
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Device String (-> Texture) (:features :js-ffi) (:async)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.gpu
          :require $ |@triadica/lagopus :refer $ createTextureFromSource initializeContext
    'lagopus.main $ %{} 'FileEntry
      :defs $ {}
        '*global-textures $ %{} 'CodeEntry
          :doc "|track textures with a hashmap, this is global states passing to container"
          :code $ quote $ defref *global-textures ({})
          :examples $ []
          :schema $ quote $ Ref (Map Tag gpu/Texture)
        '*store $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *store
            {}
              :states $ {}
              :tab :axis
          :examples $ []
          :schema $ quote $ Ref (Map Tag Dynamic) (:open :cache)
        'DemoOp $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum DemoOp
            :state (List Tag) (Map Tag DemoPosition)
            :tab Tag
          :examples $ []
          :schema $ quote EnumDef
        'DemoPosition $ %{} 'CodeEntry
          :doc "|Demo control position accepts the initial numeric list or a V3 emitted by dragging; this is demo state, not the renderer input contract."
          :code $ quote $ defunion DemoPosition (List Number) quaternion.vector/V3
          :examples $ []
          :schema $ quote UnionDef
          :tests $ [] $ %{} 'TestEntry (:name |accepts-list-and-vector)
            :code $ quote $ do
              match
                try-decode-map-as
                  {} $ :pos $ [] 60 0 0
                  Map Tag DemoPosition
                (:ok _) &unit
                (:err message) (raise message)
              match
                try-decode-map-as
                  {} $ :pos $ quaternion.vector/v3 1 2 3
                  Map Tag DemoPosition
                (:ok _) &unit
                (:err message) (raise message)
              assert= true $ match
                try-decode-map-as
                  {} $ :pos :bad
                  Map Tag DemoPosition
                (:ok _) false
                (:err _) true
            :tags $ #{} :regression :unit
        'canvas $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def canvas (browser/query-canvas!)
          :examples $ []
          :schema $ quote browser/Canvas
        'dispatch! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn dispatch! (op)
            if dev? $ println op
            let
                store @*store
                next-store $ match op
                  (:state cursor data) (update-states store cursor data)
                  (:tab tab) (assoc store :tab tab)
              if (not= next-store store) (reset! *store next-store)
              , &unit
          :examples $ []
          :schema $ quote $ Fn DemoOp (-> Unit) (:features :io :state) (:open :decode)
        'load-images! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn load-images! (gpu-device *textures)
            let
                texture $ calcit.js/js-await $ gpu/load-texture! gpu-device |https://cdn.tiye.me/logo/tiye.jpg
              swap! *textures assoc :tiye texture
              , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn gpu/Device
            Ref $ Map Tag gpu/Texture
            -> Unit
            :features :js-ffi :state
            :async
        'main! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn main! ()
            if
              and bloom? $ not $ .-any mobile-info
              runtime/enable-bloom!
            if dev? $ calcit.js/load-console-formatter!
            calcit.js/js-await $ load-images!
              calcit.js/js-await $ gpu/initialize-device!
              , *global-textures
            runtime/initialize-textures!
            reset-clear-color! $ .unwrap-or bg-color $ lagopus.config/ClearColor :rgba 0.18 0.2 0.36 1
            render-app!
            runtime/start-controls!
            runtime/register-shader-result! handle-compilation
            browser/set-resize-handler! resize!
            runtime/reset-canvas! canvas
            add-watch! *store :change store-changed!
            runtime/setup-mouse! canvas
            runtime/load-gamepad!
            runtime/paint!
            if remote-control? $ runtime/setup-remote!
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :io :js-ffi :state) (:async)
        'reload! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn reload! ()
            let
                show! $ unsafe-coerce hud! $ Fn String String (-> Unit)
              if (js-nullish? build-errors)
                do (lagopus.alias/clear-object-cache!) (render-app!) (remove-watch! *store :change) (add-watch! *store :change store-changed!) (println |Reloaded.) (show! |ok~ |OK)
                show! |error $ str build-errors
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :io :js-ffi :state)
        'render-app! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn render-app! ()
            let
                tree $ comp-container @*store @*global-textures
              runtime/render-tree! tree dispatch!
              runtime/paint!
          :examples $ []
          :schema $ quote $ Fn (-> Unit) (:features :io :state)
        'resize! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn resize! (_event) (runtime/reset-canvas! canvas) (runtime/initialize-textures!) (runtime/paint!)
          :examples $ []
          :schema $ quote $ Fn JsObject (-> Unit)
        'store-changed! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn store-changed! (_next _previous) (render-app!)
          :examples $ []
          :schema $ quote $ Fn (Map Tag Dynamic) (Map Tag Dynamic) (-> Unit) (:features :io :state) (:open :decode)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.main
          :require
            lagopus.comp.container :refer $ comp-container
            lagopus.config :refer $ dev? mobile-info bloom? bg-color remote-control?
            lagopus.util :refer $ handle-compilation reset-clear-color!
            |bottom-tip :default hud!
            |./calcit.build-errors :default build-errors
            lagopus.cursor :refer $ update-states
            lagopus.gpu :as gpu
            lagopus.browser :as browser
            lagopus.runtime :as runtime
    'lagopus.math $ %{} 'FileEntry
      :defs $ {}
        'fibo-grid-n $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn fibo-grid-n (n total)
            let
                z $ dec $ &/
                  dec $ &* 2 n
                  , total
                t $ sqrt $ &- 1 (&* z z)
                t2 $ * 2 &PI n phi
                x $ &* t $ cos t2
                y $ &* t $ sin t2
              v3 x y z
          :examples $ []
          :schema $ quote $ Fn Number Number (-> quaternion.vector/V3)
        'fibo-grid-range $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn fibo-grid-range (total)
            -> (range total)
              map $ fn (n)
                fibo-grid-n (inc n) total
          :examples $ []
          :schema $ quote $ Fn Number
            -> $ List quaternion.vector/V3
        'phi $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def phi
            * 0.5 $ dec $ sqrt 5
          :examples $ []
          :schema $ quote Number
        'require-v3 $ %{} 'CodeEntry
          :doc "|Validate an existing nominal V3 without accepting Map or List conversions. Calcit 0.31.0 preserves the validated value identity."
          :code $ quote $ defn require-v3 (value)
            if (enum? value) (decode-map-as value 'quaternion.vector/V3) (raise |Expected-V3)
          :examples $ []
          :schema $ quote $ Fn Input (-> quaternion.vector/V3) (:generics Input) (:open :decode)
        'rotate-3d $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn rotate-3d (origin axis-0 angle p)
            let
                cos-d $ cos angle
                sin-d $ sin angle
                p-v $ &v- p origin
                h $ v-dot axis-0 p-v
                h-v $ v-scale axis-0 h
                flat-p-v $ &v- p-v h-v
                rot-direction $ v-normalize $ v-cross flat-p-v axis-0
                rot-v $ v-scale rot-direction $ v-length flat-p-v
              v+ origin h-v (v-scale flat-p-v cos-d) (v-scale rot-v sin-d)
          :examples $ []
          :schema $ quote $ Fn quaternion.vector/V3 quaternion.vector/V3 Number quaternion.vector/V3 (-> quaternion.vector/V3) (:features :io)
        'rotate-3d-fn $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn rotate-3d-fn (origin axis angle)
            let
                axis-0 $ v-normalize axis
                cos-d $ cos angle
                sin-d $ sin angle
              defn rotate-3d-apply (p)
                hint-fn $ Fn quaternion.vector/V3 $ -> quaternion.vector/V3
                let
                    p-v $ &v- p origin
                    h $ v-dot axis-0 p-v
                    h-v $ v-scale axis-0 h
                    flat-p-v $ &v- p-v h-v
                    rot-direction $ v-normalize $ v-cross flat-p-v axis-0
                    rot-v $ v-scale rot-direction $ v-length flat-p-v
                  v+ origin h-v (v-scale flat-p-v cos-d) (v-scale rot-v sin-d)
          :examples $ []
          :schema $ quote $ Fn quaternion.vector/V3 quaternion.vector/V3 Number
            -> $ Fn quaternion.vector/V3 $ -> quaternion.vector/V3
            :features :io
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.math
          :require $ quaternion.vector :refer $ v-dot v-normalize &v- v-scale v-cross v+ &v+ v-length v3
    'lagopus.runtime $ %{} 'FileEntry
      :defs $ {}
        'enable-bloom! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn enable-bloom! ()
            let
                invoke! $ unsafe-coerce enableBloom $ Fn (-> Unit)
              invoke!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi)
        'initialize-textures! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn initialize-textures! ()
            let
                invoke! $ unsafe-coerce initializeCanvasTextures $ Fn (-> Unit)
              invoke!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi)
        'load-gamepad! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn load-gamepad! ()
            let
                invoke! $ unsafe-coerce loadGamepadControl $ Fn (-> Unit)
              invoke!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi)
        'paint! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn paint! ()
            let
                invoke! $ unsafe-coerce paintLagopusTree $ Fn (-> Unit)
              invoke!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi)
        'register-shader-result! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn register-shader-result! (handler)
            let
                register! $ unsafe-coerce registerShaderResult $ Fn
                  Fn lagopus.util/CompilationInfo String $ -> Unit
                  -> Unit
              register! handler
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn
            Fn CompilationInfo String $ -> Unit
            -> Unit
            :features :js-ffi
        'render-tree! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn render-tree! (tree dispatch!)
            let
                render! $ unsafe-coerce renderLagopusTree $ Fn JsObject
                  Fn Op (-> Unit) (:features :io :state)
                  -> Unit
              render! tree dispatch!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject
            Fn Op (-> Unit) (:features :io :state)
            -> Unit
            :generics Op
            :features :io :js-ffi :state
        'reset-canvas! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn reset-canvas! (canvas)
            let
                invoke! $ unsafe-coerce resetCanvasSize $ Fn lagopus.browser/Canvas (-> Unit)
              invoke! canvas
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Canvas (-> Unit) (:features :js-ffi)
        'setup-mouse! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn setup-mouse! (canvas)
            let
                invoke! $ unsafe-coerce setupMouseEvents $ Fn lagopus.browser/Canvas (-> Unit)
              invoke! canvas
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Canvas (-> Unit) (:features :js-ffi)
        'setup-remote! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn setup-remote! ()
            let
                invoke! $ unsafe-coerce setupRemoteControl $ Fn (-> Unit)
              invoke!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi)
        'start-controls! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn start-controls! ()
            let
                render! $ unsafe-coerce renderControl $ Fn (-> Unit)
                control! $ unsafe-coerce onControlEvent $ Fn Number JsObject JsObject (-> Unit)
                start! $ unsafe-coerce startControlLoop $ Fn Number
                  Fn Number JsObject JsObject $ -> Unit
                  -> Unit
              render!
              start! 10 control!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.runtime
          :require
            |@triadica/lagopus :refer $ enableBloom initializeCanvasTextures paintLagopusTree resetCanvasSize setupMouseEvents loadGamepadControl onControlEvent registerShaderResult renderLagopusTree
            |@triadica/touch-control :refer $ renderControl startControlLoop
            |@triadica/lagopus/lib/remote-control.mjs :refer $ setupRemoteControl
            lagopus.browser :refer $ Canvas
            lagopus.util :refer $ CompilationInfo
    'lagopus.util $ %{} 'FileEntry
      :defs $ {}
        'ColorAtom $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait ColorAtom
            .reset $ Fn ColorAtom JsObject $ -> Unit
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'CompilationInfo $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait CompilationInfo (:messages 'lagopus.util/ShaderMessages)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'ShaderMessage $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait ShaderMessage (:line-num 'Number) (:line-pos 'Number) (:message 'String)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'ShaderMessages $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait ShaderMessages
            .at $ Fn lagopus.util/ShaderMessages Number $ -> (JsNullish lagopus.util/ShaderMessage)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'handle-compilation $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn handle-compilation (info code)
            let
                messages $ .-messages info
                error $ messages .at 0
              if (js-present? error)
                let
                    line-num $ .-line-num error
                    line-pos $ .-line-pos error
                    lines $ .split-lines code
                    message $ str line-num "| "
                      .unwrap-or
                        nth lines $ dec line-num
                        , |
                      , &newline
                        .join-string
                          repeat "| " $ +
                            count $ str line-num
                            , line-pos
                          , |
                        , "|^ " $ .-message error
                    log! $ unsafe-coerce js/console.error $ Fn String (-> Unit)
                    show! $ unsafe-coerce hud! $ Fn String String (-> Unit)
                  log! $ str "|WGSL Error:" &newline message
                  show! |error $ str "|WGSL Errors:" &newline message
              , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn CompilationInfo String (-> Unit) (:features :js-ffi)
        'reset-clear-color! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn reset-clear-color! (color)
            let
                color-atom $ js-cast atomClearColor ColorAtom
                host-color $ if (enum? color)
                  match color
                    (:rgba r g b a)
                      js-object
                        :r $ decode-map-as r 'Number
                        :g $ decode-map-as g 'Number
                        :b $ decode-map-as b 'Number
                        :a $ decode-map-as a 'Number
                    _ $ raise $ str "|unknown color: " color
                  unsafe-coerce (calcit.js/to-js-data color) JsObject
              color-atom .reset host-color
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Color (-> Unit) (:generics Color) (:features :js-ffi) (:open :decode)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.util
          :require (|bottom-tip :default hud!)
            |@triadica/lagopus/lib/global :refer $ atomClearColor
