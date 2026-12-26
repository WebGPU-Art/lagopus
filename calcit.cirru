
{}
  :about "|Machine-generated snapshot. Do not edit directly — changes will be overwritten. Use `calcit query` to inspect and `calcit edit`/`calcit tree` to modify. Run `calcit docs agents --contract` before mutations; use `--full` for first orientation or changed contract digest. Manual edits must follow format and schema conventions, then run `calcit edit format`."
  :package |lagopus
  :entries $ {} $ :default
    {} (:description |) (:init-fn 'lagopus.main/main!) (:mode :js) (:reload-fn 'lagopus.main/reload!) (:target :browser)
      :feature-policy $ {}
      :modules $ [] |quaternion/ |js-ffi/ |webgpu-ffi.calcit/
      :type-slots $ {}
  :files $ {}
    'lagopus.alias $ %{} 'FileEntry
      :defs $ {}
        '*object-cache $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *object-cache ({})
          :examples $ []
          :schema $ quote $ Ref
            Map Number $ Result JsObject String
        'AttrShorthand $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum AttrShorthand (:float32 Tag) (:float32x2 Tag) (:float32x3 Tag) (:float32x4 Tag) (:uint32 Tag) (:sint32 Tag)
          :examples $ []
          :schema $ quote EnumDef
        'AttrSourceValue $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion AttrSourceValue String Tag Number Bool
          :examples $ []
          :schema $ quote UnionDef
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
        'OptionValue $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion OptionValue Bool Number String Tag quaternion.vector/V3 quaternion.complex/Complex lagopus.gpu/Texture AttrShorthand IndexedVertex VertexRow JsValue
            Fn (-> JsValue) (:features :js-ffi)
            List OptionValue
            Map Tag OptionValue
          :examples $ []
          :schema $ quote UnionDef
        'VertexAttribute $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion VertexAttribute Number quaternion.vector/V3 (List Number)
          :examples $ []
          :schema $ quote UnionDef
        'VertexFormat $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion VertexFormat Tag String
          :examples $ []
          :schema $ quote UnionDef
        'VertexRow $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum VertexRow (:v1 VertexAttribute) (:v2 VertexAttribute VertexAttribute) (:v3 VertexAttribute VertexAttribute VertexAttribute) (:v6 VertexAttribute VertexAttribute VertexAttribute VertexAttribute VertexAttribute VertexAttribute) (:v7 VertexAttribute VertexAttribute VertexAttribute VertexAttribute VertexAttribute VertexAttribute VertexAttribute)
          :examples $ []
          :schema $ quote EnumDef
        'attr-source $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn attr-source (v) v
          :examples $ []
          :schema $ quote $ Fn AttrSourceValue (-> AttrSourceValue)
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
            match
              js-value:as-object $ js-value:from value
              (:some obj) (Result :ok obj)
              (:none) (Result :err "|Expected a cached renderer host object")
          :examples $ []
          :schema $ quote $ Fn Input
            -> $ Result JsObject String
            :generics Input
            :features :js-ffi
        'clear-object-cache! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn clear-object-cache! ()
            reset! *object-cache $ {}
            , &unit
          :examples $ []
          :schema $ quote $ Fn (-> Unit) (:features :state)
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
                  fn-type $ Fn Number $ -> Unit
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
                match data
                  (:vertex a b)
                    match idx
                      0 $ write-attribute! a write!
                      1 $ write-attribute! b write!
                      _ $ raise "|vertex attribute index out of bounds"
                  (:v1 a)
                    match idx
                      0 $ write-attribute! a write!
                      _ $ raise "|vertex attribute index out of bounds"
                  (:v2 a b)
                    match idx
                      0 $ write-attribute! a write!
                      1 $ write-attribute! b write!
                      _ $ raise "|vertex attribute index out of bounds"
                  (:v3 a b c)
                    match idx
                      0 $ write-attribute! a write!
                      1 $ write-attribute! b write!
                      2 $ write-attribute! c write!
                      _ $ raise "|vertex attribute index out of bounds"
                  (:v6 a b c d e f)
                    match idx
                      0 $ write-attribute! a write!
                      1 $ write-attribute! b write!
                      2 $ write-attribute! c write!
                      3 $ write-attribute! d write!
                      4 $ write-attribute! e write!
                      5 $ write-attribute! f write!
                      _ $ raise "|vertex attribute index out of bounds"
                  (:v7 a b c d e f g)
                    match idx
                      0 $ write-attribute! a write!
                      1 $ write-attribute! b write!
                      2 $ write-attribute! c write!
                      3 $ write-attribute! d write!
                      4 $ write-attribute! e write!
                      5 $ write-attribute! f write!
                      6 $ write-attribute! g write!
                      _ $ raise "|vertex attribute index out of bounds"
                  _ $ raise "|unknown vertex record"
              (map? data)
                let
                    row $ decode-map-as data $ Map Tag VertexAttribute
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
                  (:some value)
                    match value
                      (List xs)
                        map xs $ fn (item)
                          fn-type $ Fn OptionValue $ -> Texture
                          match item
                            (Texture t) t
                            _ $ raise "|Expected lagopus.gpu/Texture in :textures"
                      _ $ raise "|Expected List in :textures"
                  (:none) ([])
                make-renderer! core-gpu/create-renderer
                make-u32buffer! core-gpu/u32buffer
              contract/expect-object |renderer $ make-renderer! $ js-object
                :shader $ inject-shader-snippets $ decode-map-as
                  .unwrap $ get options :shader
                  , 'String
                :topology $ to-string $ decode-map-as
                  .unwrap $ get options :topology
                  , 'Tag
                :attrsList $ calcit.js/to-js-data attrs-list
                :verticesLength vertices-size
                :vertices $ calcit.js/js-array & buffers
                :hitRegion js/null
                :indices $ match (present-option indices)
                  (:none) js/undefined
                  (:some indices)
                    let
                        arr $ calcit.js/js-array
                        *len $ ref 0
                        collect! $ fn (x)
                          fn-type $ Fn Number (-> Unit) (:features :js-ffi)
                          calcit.js/aset arr @*len x
                          swap! *len inc
                          , &unit
                      collect-array! (decode-index-chunk indices) collect!
                      contract/expect-object |index-buffer $ make-u32buffer! arr
                :getParams $ match (get options :get-params)
                  (:some value) (js-value:from value)
                  (:none) (js-value:from js/null)
                :textures $ calcit.js/js-array & textures
                :label $ match (get options :label)
                  (:some value) (js-value:from value)
                  (:none) (js-value:from js/null)
                :computeOptions $ match (get options :compute-options)
                  (:some value) (js-value:from value)
                  (:none) (js-value:from js/null)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag OptionValue)
            List $ Map Tag AttrSourceValue
            , Number (List NumberBuffer) (-> JsObject) (:features :js-ffi :state)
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
                  fn-type $ Fn String $ -> Bool
                  , true
            :tags $ #{} :unit
        'decode-vertex-attribute $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn decode-vertex-attribute (value)
            cond
                enum? value
                match value
                  (:v3 x y z)
                    quaternion.vector/v3 (decode-map-as x Number) (decode-map-as y Number) (decode-map-as z Number)
                  _ $ raise "|Expected :v3 vertex attribute"
              (list? value)
                decode-map-as value $ List Number
              true $ decode-map-as value Number
          :examples $ []
          :schema $ quote $ Fn Input (-> VertexAttribute) (:generics Input) (:open :decode)
        'empty-options $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn empty-options ()
            assert-type ({}) (Map Tag OptionValue)
          :examples $ []
          :schema $ quote $ Fn
            -> $ Map Tag OptionValue
        'expand-attr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn expand-attr (x)
            if (enum? x)
              match x
                (:float32 field)
                  {}
                    :field $ attr-source $ decode-map-as field 'Tag
                    :format $ attr-source :float32
                (:float32x2 field)
                  {}
                    :field $ attr-source $ decode-map-as field 'Tag
                    :format $ attr-source :float32x2
                (:float32x3 field)
                  {}
                    :field $ attr-source $ decode-map-as field 'Tag
                    :format $ attr-source :float32x3
                (:float32x4 field)
                  {}
                    :field $ attr-source $ decode-map-as field 'Tag
                    :format $ attr-source :float32x4
                (:uint32 field)
                  {}
                    :field $ attr-source $ decode-map-as field 'Tag
                    :format $ attr-source :uint32
                (:sint32 field)
                  {}
                    :field $ attr-source $ decode-map-as field 'Tag
                    :format $ attr-source :sint32
                _ $ raise "|Unknown attribute shorthand"
              decode-map-as x $ Map Tag AttrSourceValue
          :examples $ []
          :schema $ quote $ Fn Input
            -> $ Map Tag AttrSourceValue
            :generics Input
            :open :decode
        'group $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defmacro group (a & children)
            quasiquote $ group-list ~a $ [] ~@children
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Macro (Expr Options)
            & $ Expr $ JsNullish JsObject
            -> $ Expr JsObject
            :generics Options
        'group-list $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn group-list (a children)
            if
              not $ or
                .none? $ present-option $ Some a
                &= a $ {}
              eprintln "|group options is not used at current" a
            js-object (:type |group)
              :children $ calcit.js/js-array & children
          :examples $ []
          :schema $ quote $ Fn Options
            List $ JsNullish JsObject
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
                fn-type $ Fn Number (-> JsObject) (:features :js-ffi)
                calcit.js/js-array
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Number (-> JsObject) (:features :js-ffi)
        'memo-object $ %{} 'CodeEntry
          :doc "|Memoize a zero-argument callback using its original function identity, then check that the cached value is a renderer host object."
          :code $ quote $ defn memo-object (f)
            match (memo-object-result f)
              (:ok obj) obj
              (:err msg) (raise msg)
          :examples $ []
          :schema $ quote $ Fn
            Fn (-> R) (:features :io :state)
            -> JsObject
            :generics R
            :features :io :js-ffi :state
          :tests $ [] $ %{} 'TestEntry (:expect-trap |js-value:from) (:name |reject-cached-calcit-values)
            :code $ quote $ let
                calls $ ref 0
                make! $ fn () (swap! calls inc) 42
              memo-object make!
        'memo-object-result $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn memo-object-result (f)
            let
                key $ &hash f
                cached $ &map:get @*object-cache key
              match cached
                (:some res) res
                (:none)
                  let
                      res $ checked-cached-object $ f
                    reset! *object-cache $ assoc @*object-cache key res
                    , res
          :examples $ []
          :schema $ quote $ Fn
            Fn (-> R) (:features :io :state)
            -> $ Result JsObject String
            :generics R
            :features :io :js-ffi :state
        'object $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn object (options)
            let
                attrs-raw $ match
                  .unwrap $ get options :attrs-list
                  (List xs) xs
                  _ $ raise "|Expected List in :attrs-list"
                attrs-list $ map attrs-raw read-attribute-layout
                data $ .unwrap $ get options :data
                vertices-size $ count-recursive data
                alloc-buffer! core-gpu/new-buffer-format-length
                buffers $ map-indexed attrs-list $ fn (idx attr)
                  fn-type $ Fn Number AttributeLayout (-> NumberBuffer) (:features :js-ffi)
                  let
                      buffer $ js-cast
                        alloc-buffer! (attr :format) vertices-size
                        , lagopus.alias/NumberBuffer
                      *offset $ ref 0
                      field $ decode-map-as
                        .unwrap $ get (attr :source) :field
                        , 'Tag
                      write! $ fn (x)
                        fn-type $ Fn Number (-> Unit) (:features :js-ffi)
                        calcit.js/aset buffer @*offset x
                        swap! *offset inc
                        , &unit
                    collect-from-records! data field idx write!
                    if
                      not= @*offset $ buffer :length
                      eprintln "|buffer size guessed incorrectly"
                    , buffer
              create-object! options
                map attrs-list $ fn (attr) (attr :source)
                , vertices-size buffers
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag OptionValue) (-> JsObject) (:features :io :js-ffi :state)
        'object-writer $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn object-writer (options)
            object-writer-with options
              fn (collect!)
                fn-type $ Fn
                  Fn
                    List $ List OptionValue
                    -> Unit
                  -> Unit
                let
                    writer $ .unwrap $ get options :writer
                  invoke-legacy-writer! writer collect!
                , &unit
              fn (record idx)
                let
                    data $ .unwrap $ nth record (inc idx)
                  match
                    .unwrap $ nth record 0
                    (Tag t)
                      if
                        not $ &= :vertex t
                        eprintln "|expected :vertex tag" record
                    _ $ eprintln "|expected :vertex tag" record
                  decode-vertex-attribute data
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag OptionValue) (-> JsObject) (:features :io :js-ffi :state)
        'object-writer-with $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn object-writer-with (options writer attribute-at)
            let
                attrs-raw $ match
                  .unwrap $ get options :attrs-list
                  (List xs) xs
                  _ $ raise "|Expected List in :attrs-list"
                attrs-list $ map attrs-raw read-attribute-layout
                attribute-count $ count attrs-list
                attribute-indices $ range attribute-count
                bundles $ make-empty-js-arrays attribute-count
                lengths $ calcit.js/js-array & $ map attribute-indices
                  fn (_idx) 0
                *counter $ ref 0
                collect! $ fn (chunk)
                  fn-type $ Fn (List Vertex) (-> Unit) (:features :js-ffi)
                  &doseq (record chunk) (swap! *counter inc)
                    &doseq (idx attribute-indices)
                      let
                          arr $ calcit.js/aget bundles idx
                          *len $ ref $ decode-map-as (calcit.js/aget lengths idx) Number
                          write! $ fn (value)
                            fn-type $ Fn Number (-> Unit) (:features :js-ffi)
                            calcit.js/aset arr @*len value
                            swap! *len inc
                            , &unit
                        pack-vertex-attribute! (attribute-at record idx) write!
                        calcit.js/aset lengths idx @*len
                  , &unit
              writer collect!
              let
                  alloc-buffer-array! core-gpu/new-buffer-format-array
                  buffers $ map-indexed attrs-list $ fn (idx attr)
                    fn-type $ Fn Number AttributeLayout (-> NumberBuffer) (:features :js-ffi)
                    js-cast
                      alloc-buffer-array! (attr :format) (calcit.js/aget bundles idx)
                      , lagopus.alias/NumberBuffer
                create-object! options
                  map attrs-list $ fn (attr) (attr :source)
                  , @*counter buffers
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag OptionValue)
            Fn
              Fn (List Vertex) (-> Unit)
              -> Unit
            Fn Vertex Number $ -> VertexAttribute
            -> JsObject
            :generics Vertex
            :features :io :js-ffi :state
        'opt $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn opt (value) value
          :examples $ []
          :schema $ quote $ Fn OptionValue (-> OptionValue)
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
                  fn-type $ Fn Number $ -> Unit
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
          :require (lagopus.core.gpu :as core-gpu)
            lagopus.config :refer $ inline-shader
            lagopus.browser :as browser
            lagopus.gpu :refer $ Texture
            js-ffi.contract :as contract
    'lagopus.app $ %{} 'FileEntry
      :defs $ {}
        '*gallery-cache $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *gallery-cache ({})
          :examples $ []
          :schema $ quote $ Ref (Map Tag JsObject)
        '*gallery-demos $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *gallery-demos ([])
          :examples $ []
          :schema $ quote $ Ref (List OpticalDemoSpec)
        '*gallery-tab $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *gallery-tab :default
          :examples $ []
          :schema $ quote $ Ref Tag
        'GalleryConfig $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defstruct GalleryConfig
            :demos $ List OpticalDemoSpec
            :default-tab Tag
          :examples $ []
          :schema $ quote StructDef
        'gallery-config $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn gallery-config (demos default-tab) (GalleryConfig :demos demos :default-tab default-tab)
          :examples $ []
          :schema $ quote $ Fn (List OpticalDemoSpec) Tag (-> GalleryConfig)
        'gallery-hud-tabs $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn gallery-hud-tabs (demos)
            map demos $ fn (spec)
              fn-type $ Fn OpticalDemoSpec $ -> HudTabItem
              hud-tab (:id spec) (:title spec) (:group spec)
          :examples $ []
          :schema $ quote $ Fn (List OpticalDemoSpec)
            -> $ List HudTabItem
        'mount-optics-gallery! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn mount-optics-gallery! (config)
            let
                demos $ :demos config
                tabs $ map demos $ fn (s)
                  fn-type $ Fn OpticalDemoSpec $ -> Tag
                  :id s
                canvas $ browser/query-canvas!
              if
                and bloom? $ not $ mobile-info :any
                runtime/enable-bloom!
              if dev? $ calcit.js/load-console-formatter!
              calcit.js/js-await $ gpu/initialize-device!
              runtime/initialize-textures!
              reset-clear-color! $ .unwrap-or bg-color $ lagopus.config/ClearColor :rgba 0.04 0.06 0.12 1
              reset! *gallery-demos demos
              reset! *gallery-tab $ read-url-tab! (:default-tab config) tabs
              render-gallery!
              runtime/start-controls!
              runtime/register-shader-result! handle-compilation
              browser/set-resize-handler! $ fn (_e)
                fn-type $ Fn JsObject (-> Unit) (:features :js-ffi :state)
                runtime/reset-canvas! canvas
                runtime/initialize-textures!
                runtime/paint!
              runtime/reset-canvas! canvas
              runtime/setup-mouse! canvas
              runtime/paint!
              if remote-control? $ runtime/setup-remote!
              , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn GalleryConfig (-> Unit) (:features :io :js-ffi :state) (:async)
        'reload-optics-gallery! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn reload-optics-gallery! () (clear-object-cache!) (dispose-all-scenes!)
            reset! *gallery-cache $ {}
            render-gallery!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :io :js-ffi :state)
        'render-gallery! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn render-gallery! ()
            let
                demos @*gallery-demos
                tab @*gallery-tab
                scene-opt $ match (get @*gallery-cache tab)
                  (:some cached) (Some cached)
                  (:none)
                    match (find-demo demos tab)
                      (:none) None
                      (:some spec)
                        let
                            s $ create-optical-demo! spec
                          swap! *gallery-cache assoc tab s
                          Some s
                tree $ match scene-opt
                  (:some s)
                    group ({}) s
                  (:none)
                    group $ {}
                active-val $ match scene-opt
                  (:some s) (js-value:from s)
                  (:none) (js-value:from js/null)
                noop-dispatch! $ fn (_op)
                  fn-type $ Fn Tag (-> Unit) (:features :io :state)
                  , &unit
              runtime/render-tree! tree noop-dispatch!
              runtime/paint!
              match scene-opt
                (:some _) (start-animation!)
                (:none) (stop-animation!)
              sync-showcase-hud! (gallery-hud-tabs demos) tab active-val $ fn (next-tab)
                fn-type $ Fn Tag (-> Unit) (:features :io :state)
                reset! *gallery-tab next-tab
                render-gallery!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :io :js-ffi :state)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.app
          :require
            lagopus.optics :refer $ OpticalDemoSpec HudTabItem hud-tab find-demo create-optical-demo! start-animation! stop-animation! dispose-all-scenes! read-url-tab! sync-showcase-hud!
            lagopus.runtime :as runtime
            lagopus.gpu :as gpu
            lagopus.browser :as browser
            lagopus.config :refer $ dev? mobile-info bloom? bg-color remote-control?
            lagopus.util :refer $ handle-compilation reset-clear-color!
            lagopus.alias :refer $ group clear-object-cache!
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
            :onresize $ Fn JsObject (-> Unit) (:features :state)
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
              match
                js-nullish->option $ document-host .query-selector |canvas
                (:some canvas) canvas
                (:none) (raise "|Missing canvas element")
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
                detect $ js-cast ismobile $ Fn JsObject (-> MobileInfo)
              detect $ contract/expect-object |navigator js/window.navigator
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
            Fn JsObject (-> Unit) (:features :state)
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
    'lagopus.camera-rig $ %{} 'FileEntry
      :defs $ {}
        '*autopilot-enabled $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *autopilot-enabled false
          :examples $ []
          :schema $ quote $ Ref Bool
        '*autopilot-mode $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *autopilot-mode :manual
          :examples $ []
          :schema $ quote $ Ref Tag
        '*autopilot-phase $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *autopilot-phase 0
          :examples $ []
          :schema $ quote $ Ref Number
        '*autopilot-speed $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *autopilot-speed 0.08
          :examples $ []
          :schema $ quote $ Ref Number
        '*keyframes $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *keyframes
            assert-type ([]) (List CameraKeyframe)
          :examples $ []
          :schema $ quote $ Ref (List CameraKeyframe)
        'CameraKeyframe $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defstruct CameraKeyframe
            :pos $ List Number
            :fwd $ List Number
            :target $ List Number
            :up $ List Number
            :scale Number
          :examples $ []
          :schema $ quote StructDef
        'NavigatorGamepadHost $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait NavigatorGamepadHost
            .get-gamepads $ Fn NavigatorGamepadHost $ -> JsValue
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'apply-camera-state-js! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn apply-camera-state-js! (state)
            if (js-nullish? state) &unit $ let
                pos $ raw-prop state |pos
                fwd $ raw-prop state |fwd
                up $ raw-prop state |up
                sc $ raw-prop state |scale
              if
                not $ js-nullish? pos
                let
                    v $ decode-map-as (calcit.js/to-calcit-data pos) (List Number)
                  reset! persp/*viewer-position v
                  , &unit
                , &unit
              if
                not $ js-nullish? fwd
                let
                    v $ decode-map-as (calcit.js/to-calcit-data fwd) (List Number)
                  reset! persp/*viewer-forward $ persp/v-normalize v
                  , &unit
                , &unit
              if
                not $ js-nullish? up
                let
                    v $ decode-map-as (calcit.js/to-calcit-data up) (List Number)
                  reset! persp/*viewer-upward $ persp/v-normalize v
                  , &unit
                , &unit
              if
                not $ js-nullish? sc
                let
                    n $ decode-map-as (calcit.js/to-calcit-data sc) Number
                  if (> n 0.05) (persp/set-viewer-scale! n) &unit
                , &unit
              , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (-> Unit) (:features :js-ffi :state) (:open :decode)
        'autopilot-enabled? $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn autopilot-enabled? () @*autopilot-enabled
          :examples $ []
          :schema $ quote $ Fn (-> Bool) (:features :state)
        'capture-camera-bookmark! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn capture-camera-bookmark! ()
            let
                pos @persp/*viewer-position
                fwd @persp/*viewer-forward
                up @persp/*viewer-upward
                scale @persp/*viewer-scale
                target $ persp/v-add pos $ persp/v-scale fwd 600
                next $ conj @*keyframes $ CameraKeyframe :pos pos :fwd fwd :target target :up up :scale scale
              reset! *keyframes next
              .len next
          :examples $ []
          :schema $ quote $ Fn (-> Number) (:features :state)
        'catmull-rom $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn catmull-rom (p0 p1 p2 p3 t)
            let
                t2 $ * t t
                t3 $ * t2 t
              * 0.5 $ + (* 2 p1)
                * (- p2 p0) t
                *
                  + (* 2 p0) (* -5 p1) (* 4 p2) (- 0 p3)
                  , t2
                *
                  + (- 0 p0) (* 3 p1) (* -3 p2) p3
                  , t3
          :examples $ []
          :schema $ quote $ Fn Number Number Number Number Number (-> Number)
        'catmull-rom-v3 $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn catmull-rom-v3 (a b c d t)
            []
              catmull-rom (persp/v-at a 0) (persp/v-at b 0) (persp/v-at c 0) (persp/v-at d 0) t
              catmull-rom (persp/v-at a 1) (persp/v-at b 1) (persp/v-at c 1) (persp/v-at d 1) t
              catmull-rom (persp/v-at a 2) (persp/v-at b 2) (persp/v-at c 2) (persp/v-at d 2) t
          :examples $ []
          :schema $ quote $ Fn (List Number) (List Number) (List Number) (List Number) Number
            -> $ List Number
        'clear-camera-bookmarks! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn clear-camera-bookmarks! ()
            reset! *keyframes $ assert-type ([]) (List CameraKeyframe)
            reset! *autopilot-enabled false
            , &unit
          :examples $ []
          :schema $ quote $ Fn (-> Unit) (:features :state)
        'find-connected-gamepad $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn find-connected-gamepad ()
            let
                nav $ raw-prop (js-value:from js/globalThis) |navigator
              if (js-nullish? nav) (js-value:from js/null)
                let
                    get-pads $ raw-prop nav |getGamepads
                  if (js-nullish? get-pads) (js-value:from js/null)
                    let
                        nav-host $ js-cast nav NavigatorGamepadHost
                        pads $ .get-gamepads nav-host
                        n $ raw-arr-len pads
                      loop
                          idx 0
                        if (< idx n)
                          let
                              p $ js-value:from $ calcit.js/aget pads idx
                            if
                              and
                                not $ js-nullish? p
                                = true $ decode-map-as
                                  calcit.js/to-calcit-data $ raw-prop p |connected
                                  , Bool
                              , p $ recur $ inc idx
                          js-value:from js/null
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsValue) (:features :js-ffi) (:open :decode)
        'get-camera-bookmark-count $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-camera-bookmark-count () (.len @*keyframes)
          :examples $ []
          :schema $ quote $ Fn (-> Number) (:features :state)
        'get-camera-state-js $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-camera-state-js ()
            js-object
              :pos $ persp/get-viewer-position-js
              :fwd $ persp/get-viewer-forward-js
              :up $ persp/get-viewer-upward-js
              :scale @persp/*viewer-scale
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsObject) (:features :js-ffi :state)
        'make-target-kf $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn make-target-kf (pos target up scale)
            CameraKeyframe :pos pos :fwd
              persp/v-normalize $ persp/v-sub target pos
              , :target target :up up :scale scale
          :examples $ []
          :schema $ quote $ Fn (List Number) (List Number) (List Number) Number (-> CameraKeyframe)
        'poll-camera-gamepad! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn poll-camera-gamepad! (menu-open?)
            if menu-open? &unit $ let
                pad $ find-connected-gamepad
              if (js-nullish? pad) &unit $ let
                  axes $ raw-prop pad |axes
                  buttons $ raw-prop pad |buttons
                  b4 $ read-gamepad-btn buttons 4
                  b5 $ read-gamepad-btn buttons 5
                  b6 $ read-gamepad-btn buttons 6
                  b7 $ read-gamepad-btn buttons 7
                  b12 $ read-gamepad-btn buttons 12
                  b13 $ read-gamepad-btn buttons 13
                  b14 $ read-gamepad-btn buttons 14
                  b15 $ read-gamepad-btn buttons 15
                  lx $ read-gamepad-axis axes 0
                  ly $ read-gamepad-axis axes 1
                  rx $ read-gamepad-axis axes 2
                  ry $ read-gamepad-axis axes 3
                  th state/threshold
                  dlx $ if
                    > (abs lx) th
                    , lx 0
                  dly $ if
                    > (abs ly) th
                    , ly 0
                  drx $ if
                    > (abs rx) th
                    , rx 0
                  dry $ if
                    > (abs ry) th
                    , ry 0
                  dpitch $ let
                      v $ - b12 b13
                    if
                      > (abs v) th
                      , v 0
                  dspin $ let
                      v $ - b15 b14
                    if
                      > (abs v) th
                      , v 0
                  speedy $ if
                    or (> b4 0.5) (> b5 0.5)
                    , 8 1
                  faster $ if (> speedy 4) 4 1
                  ss $ / speedy @persp/*viewer-scale
                  moved $ or (not= dlx 0) (not= dly 0) (not= drx 0) (not= dry 0) (not= dpitch 0) (not= dspin 0) (> b6 0.5) (> b7 0.5)
                persp/move-viewer-by! (* drx 10 ss)
                  * (- 0 dry) 10 ss
                  * dly 10 ss
                persp/rotate-glance-by! (* -0.1 faster dlx) (* 0.05 faster dpitch)
                persp/spin-glance-by! $ * 0.1 faster dspin
                if (> b6 0.5)
                  persp/change-scale-by! $ * 0.01 speedy
                  , &unit
                if (> b7 0.5)
                  persp/change-scale-by! $ * -0.01 speedy
                  , &unit
                if moved
                  do (reset! *autopilot-enabled false) (core-gpu/paint-lagopus-tree!)
                  , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Bool (-> Unit) (:features :js-ffi :state) (:open :decode)
        'read-gamepad-axis $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn read-gamepad-axis (axes idx)
            if (js-nullish? axes) 0 $ let
                v $ js-value:from $ calcit.js/aget axes idx
              if (js-nullish? v) 0 $ decode-map-as (calcit.js/to-calcit-data v) Number
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue Number (-> Number) (:features :js-ffi) (:open :decode)
        'read-gamepad-btn $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn read-gamepad-btn (buttons idx)
            if (js-nullish? buttons) 0 $ let
                b $ js-value:from $ calcit.js/aget buttons idx
              if (js-nullish? b) 0 $ let
                  v $ raw-prop b |value
                if (js-nullish? v) 0 $ decode-map-as (calcit.js/to-calcit-data v) Number
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue Number (-> Number) (:features :js-ffi) (:open :decode)
        'sample-spline-pos $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn sample-spline-pos (kfs phase)
            let
                n $ .len kfs
                wrapped $ wrap-phase phase n
                i1 $ floor wrapped
                t $ - wrapped i1
                i0 $ wrap-index (- i1 1) n
                i2 $ wrap-index (+ i1 1) n
                i3 $ wrap-index (+ i1 2) n
                k0 $ .unwrap $ nth kfs i0
                k1 $ .unwrap $ nth kfs i1
                k2 $ .unwrap $ nth kfs i2
                k3 $ .unwrap $ nth kfs i3
              catmull-rom-v3 (:pos k0) (:pos k1) (:pos k2) (:pos k3) t
          :examples $ []
          :schema $ quote $ Fn (List CameraKeyframe) Number
            -> $ List Number
        'set-autopilot-enabled! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-autopilot-enabled! (enabled) (reset! *autopilot-enabled enabled)
            if
              and enabled $ < (.len @*keyframes) 2
              do (reset! *autopilot-mode :manual)
                let
                    r 560
                  reset! *keyframes $ []
                    make-target-kf ([] 0 80 r) ([] 0 0 0) ([] 0 1 0) 1.0
                    make-target-kf
                      [] (* r 0.85) 160 $ * r 0.35
                      [] 0 0 0
                      [] 0 1 0
                      , 1.05
                    make-target-kf
                      [] (* r -0.7) -90 $ * r 0.65
                      [] 0 0 0
                      [] 0 1 0
                      , 0.95
                    make-target-kf
                      [] (* r -0.5) 190 $ * r -0.75
                      [] 0 0 0
                      [] 0 1 0
                      , 1.08
                , enabled
              , enabled
          :examples $ []
          :schema $ quote $ Fn Bool (-> Bool) (:features :state)
        'start-lorenz-flythrough! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn start-lorenz-flythrough! ()
            reset! *keyframes $ []
              make-target-kf ([] -440 50 1180) ([] -240 70 -80) ([] 0 1 0) 1.0
              make-target-kf ([] -680 140 680) ([] -180 80 -320) ([] -0.012 0.9999 0) 1.0
              make-target-kf ([] -180 110 260) ([] 320 70 -360) ([] 0.01 0.9999 0) 1.0
              make-target-kf ([] 480 140 -120) ([] 420 60 -680) ([] 0.014 0.9999 0) 1.0
              make-target-kf ([] 920 180 -640) ([] 220 70 -280) ([] 0.012 0.9999 0) 1.0
              make-target-kf ([] 640 210 -1140) ([] -80 60 -40) ([] 0.008 0.9999 0) 1.0
              make-target-kf ([] -220 190 -1180) ([] 40 60 140) ([] 0 1 0) 1.0
              make-target-kf ([] -880 160 -760) ([] -240 70 280) ([] -0.012 0.9999 0) 1.0
              make-target-kf ([] -900 90 220) ([] -120 50 520) ([] -0.01 0.9999 0) 1.0
              make-target-kf ([] -660 45 920) ([] -240 65 80) ([] -0.006 0.9999 0) 1.0
            reset! *autopilot-mode :forward-glide
            reset! *autopilot-phase 0
            reset! *autopilot-speed 0.055
            reset! *autopilot-enabled true
            tick-camera-autopilot! 0
            , true
          :examples $ []
          :schema $ quote $ Fn (-> Bool) (:features :state)
        'tick-camera-autopilot! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn tick-camera-autopilot! (dt-sec)
            let
                kfs @*keyframes
                n $ .len kfs
              if
                or (not @*autopilot-enabled) (< n 2)
                , &unit $ let
                    phase $ wrap-phase
                      + @*autopilot-phase $ * dt-sec @*autopilot-speed
                      , n
                    i1 $ floor phase
                    t $ - phase i1
                    i0 $ wrap-index (- i1 1) n
                    i2 $ wrap-index (+ i1 1) n
                    i3 $ wrap-index (+ i1 2) n
                    k0 $ .unwrap $ nth kfs i0
                    k1 $ .unwrap $ nth kfs i1
                    k2 $ .unwrap $ nth kfs i2
                    k3 $ .unwrap $ nth kfs i3
                    pos $ catmull-rom-v3 (:pos k0) (:pos k1) (:pos k2) (:pos k3) t
                    fwd $ if (= @*autopilot-mode :forward-glide)
                      let
                          ahead $ sample-spline-pos kfs $ + phase 0.06
                          tangent $ persp/v-normalize $ persp/v-sub ahead pos
                          target $ catmull-rom-v3 (:target k0) (:target k1) (:target k2) (:target k3) t
                          to-target $ persp/v-normalize $ persp/v-sub target pos
                        persp/v-normalize $ persp/v-add (persp/v-scale tangent 0.55) (persp/v-scale to-target 0.45)
                      persp/v-normalize $ catmull-rom-v3 (:fwd k0) (:fwd k1) (:fwd k2) (:fwd k3) t
                    raw-up $ persp/v-normalize $ catmull-rom-v3 (:up k0) (:up k1) (:up k2) (:up k3) t
                    right $ persp/v-normalize $ persp/v-cross fwd raw-up
                    up $ persp/v-normalize $ persp/v-cross right fwd
                    sc $ catmull-rom (:scale k0) (:scale k1) (:scale k2) (:scale k3) t
                    scale $ if (> sc 0.2) sc 0.2
                  reset! *autopilot-phase phase
                  reset! persp/*viewer-position pos
                  reset! persp/*viewer-forward fwd
                  reset! persp/*viewer-upward up
                  persp/set-viewer-scale! scale
          :examples $ []
          :schema $ quote $ Fn Number (-> Unit) (:features :state)
        'wrap-index $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn wrap-index (i n)
            let
                m $ .rem i n
              if (< m 0) (+ m n) m
          :examples $ []
          :schema $ quote $ Fn Number Number (-> Number)
        'wrap-phase $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn wrap-phase (p n)
            let
                q $ floor $ / p n
              - p $ * q n
          :examples $ []
          :schema $ quote $ Fn Number Number (-> Number)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.camera-rig
          :require (lagopus.core.state :as state) (lagopus.core.perspective :as persp) (lagopus.core.gpu :as core-gpu)
            lagopus.core.gpu :refer $ raw-arr-len raw-prop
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
                position $ match
                  lagopus.math/require-v3 $ .unwrap $ get props :position
                  (:v3 x y z) ([] x y z)
                host-props $ contract/expect-object |button-props $ calcit.js/to-js-data (assoc props :position position)
              widgets/comp-button host-props $ js-value:from on-click
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag lagopus.alias/OptionValue)
            Fn JsObject
              Fn Op $ -> Unit
              -> Unit
            -> JsObject
            :generics Op
            :features :js-ffi :state
        'comp-drag-point $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-drag-point (props on-drag)
            let
                color $ get props :color
                position $ get props :position
                host-props $ js-object
                  :color $ match color
                    (:some value) (calcit.js/to-js-data value)
                    (:none) js/null
                  :position $ match position
                    (:none)
                      do (eprintln "|unknown position" :none) (calcit.js/js-array 10 0 0)
                    (:some position)
                      match position
                        (quaternion.vector/V3 v) (v3-js v)
                        (List xs) (calcit.js/to-js-data xs)
                        _ $ do (eprintln "|unknown position" position) (calcit.js/js-array 10 0 0)
              widgets/comp-drag-point host-props $ js-value:from $ fn (move d!)
                fn-type $ Fn Motion
                  Fn Op $ -> Unit
                  -> Unit
                  :features :js-ffi
                on-drag
                  v3
                    .unwrap-or
                      js-nullish->option $ move .at 0
                      , 0
                    .unwrap-or
                      js-nullish->option $ move .at 1
                      , 0
                    .unwrap-or
                      js-nullish->option $ move .at 2
                      , 0
                  , d!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag lagopus.alias/OptionValue)
            Fn quaternion.vector/V3
              Fn Op $ -> Unit
              -> Unit
            -> JsObject
            :generics Op
            :features :io :js-ffi :state
            :open :decode
        'comp-flat-button $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-flat-button (props on-click)
            let
                position $ match
                  lagopus.math/require-v3 $ .unwrap $ get props :position
                  (:v3 x y z) ([] x y z)
                host-props $ contract/expect-object |flat-button-props $ calcit.js/to-js-data (assoc props :position position)
              widgets/comp-flat-button host-props $ js-value:from on-click
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Map Tag lagopus.alias/OptionValue)
            Fn JsObject
              Fn Op $ -> Unit
              -> Unit
            -> JsObject
            :generics Op
            :features :js-ffi :state
        'comp-slider $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-slider (props on-slide)
            widgets/comp-slider
              contract/expect-object |slider-props $ calcit.js/to-js-data props
              js-value:from $ fn (move d!)
                fn-type $ Fn Motion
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
          :schema $ quote $ Fn (Map Tag lagopus.alias/OptionValue)
            Fn quaternion.complex/Complex
              Fn Op $ -> Unit
              -> Unit
            -> JsObject
            :generics Op
            :features :js-ffi :state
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
          :require (lagopus.core.widgets :as widgets)
            quaternion.vector :refer $ v3
            quaternion.complex :refer $ complex
            js-ffi.contract :as contract
    'lagopus.comp.container $ %{} 'FileEntry
      :defs $ {}
        'comp-container $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-container (store)
            let
                empty-states $ assert-type ({}) (Map Tag lagopus.cursor/StateValue)
                states $ match (get store :states)
                  (:some value)
                    match value
                      (Map m) m
                      _ empty-states
                  (:none) empty-states
                tab $ match (get store :tab)
                  (:some value)
                    match value
                      (Tag t) t
                      _ :lagopus/no-tab
                  (:none) :lagopus/no-tab
              match (get-or-create-optical-scene! tab)
                (:some optical-scene)
                  group ({}) optical-scene
                (:none)
                  group ({})
                    match tab
                      :control $ comp-control-demo $ >> states :control
                      _ $ group $ {}
          :examples $ []
          :schema $ quote $ Fn (Map Tag lagopus.cursor/StateValue) (-> JsObject) (:features :io :js-ffi :state) (:open :decode)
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
                  {} $ :position $ lagopus.alias/opt ([] 0 0 0)
                  fn (change _dispatch!)
                    fn-type $ Fn quaternion.complex/Complex
                      Fn lagopus.main/DemoOp $ -> Unit
                      -> Unit
                    println |Slide change
                comp-drag-point
                  let
                      base-props $ {} $ :color
                        lagopus.alias/opt $ [] 0.6 0.6 1.0 1.0
                    match (get state :pos)
                      (:some value)
                        match value
                          (quaternion.vector/V3 v)
                            assoc base-props :position $ lagopus.alias/opt v
                          (List xs)
                            assoc base-props :position $ lagopus.alias/opt xs
                      (:none) base-props
                  fn (move d!)
                    fn-type $ Fn quaternion.vector/V3
                      Fn lagopus.main/DemoOp $ -> Unit
                      -> Unit
                    d! $ lagopus.main/DemoOp :state cursor $ assoc state :pos move
                comp-flat-button
                  {}
                    :position $ lagopus.alias/opt $ v3 100 20 0
                    :color $ lagopus.alias/opt $ [] 0.9 0.4 0.5 1
                    :size $ lagopus.alias/opt 40
                  fn (_event _dispatch!)
                    fn-type $ Fn JsObject
                      Fn lagopus.main/DemoOp $ -> Unit
                      -> Unit
                    println |CLICKED
          :examples $ []
          :schema $ quote $ Fn (Map Tag lagopus.cursor/StateValue) (-> JsObject) (:features :io :state) (:open :decode)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.comp.container
          :require
            lagopus.alias :refer $ group present-option
            lagopus.comp.button :refer $ comp-slider comp-drag-point comp-flat-button
            quaternion.vector :refer $ v3
            lagopus.cursor :refer $ >>
            lagopus.comp.optics-demos :refer $ get-or-create-optical-scene!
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
              object $ {}
                :shader $ lagopus.alias/opt wgsl-cube
                :topology $ lagopus.alias/opt $ do :line-strip :triangle-list
                :attrs-list $ lagopus.alias/opt $ [] (lagopus.alias/AttrShorthand :float32x3 :position) (lagopus.alias/AttrShorthand :float32x3 :metrics)
                :data $ lagopus.alias/opt $ []
                  lagopus.alias/VertexRow :v2
                    &v+ base $ v-scale (v3 -1 -1 -1) radius
                    v3 -1 -1 -1
                  lagopus.alias/VertexRow :v2
                    &v+ base $ v-scale (v3 -1 1 -1) radius
                    v3 -1 1 -1
                  lagopus.alias/VertexRow :v2
                    &v+ base $ v-scale (v3 -1 1 1) radius
                    v3 -1 1 1
                  lagopus.alias/VertexRow :v2
                    &v+ base $ v-scale (v3 -1 -1 1) radius
                    v3 -1 -1 1
                  lagopus.alias/VertexRow :v2
                    &v+ base $ v-scale (v3 1 -1 -1) radius
                    v3 1 -1 -1
                  lagopus.alias/VertexRow :v2
                    &v+ base $ v-scale (v3 1 1 -1) radius
                    v3 1 1 -1
                  lagopus.alias/VertexRow :v2
                    &v+ base $ v-scale (v3 1 1 1) radius
                    v3 1 1 1
                  lagopus.alias/VertexRow :v2
                    &v+ base $ v-scale (v3 1 -1 1) radius
                    v3 1 -1 1
                :indices $ lagopus.alias/opt $ [] ([] 0 1 2 0 2 3) ([] 0 1 5 0 4 5) ([] 1 2 6 1 6 5) ([] 2 3 6 3 6 7) ([] 0 3 4 3 4 7) ([] 4 5 6 4 6 7)
          :examples $ []
          :schema $ quote $ Fn (Map Tag lagopus.alias/OptionValue) (-> JsObject) (:features :io :state) (:open :decode)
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
        'MarkedPolylineChunk $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion MarkedPolylineChunk AxisStrokePoint PolylineBreak (List MarkedPolylineChunk)
          :examples $ []
          :schema $ quote UnionDef
        'MarkedPolylineInput $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion MarkedPolylineInput PolylineBreak (Tuple quaternion.vector/V3 Number Number)
          :examples $ []
          :schema $ quote UnionDef
        'MarkedPolylineOptionValue $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion MarkedPolylineOptionValue Bool Number String Tag JsValue
            Fn
              Fn MarkedPolylineChunk $ -> Unit
              -> Unit
            List MarkedPolylineOptionValue
            Map Tag MarkedPolylineOptionValue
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
        'PolylineChunk $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion PolylineChunk PolylinePoint PolylineBreak (List PolylineChunk)
          :examples $ []
          :schema $ quote UnionDef
        'PolylineInput $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion PolylineInput PolylineBreak (Tuple quaternion.vector/V3 Number)
          :examples $ []
          :schema $ quote UnionDef
        'PolylineOptionValue $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion PolylineOptionValue Bool Number String Tag JsValue
            Fn
              Fn PolylineChunk $ -> Unit
              -> Unit
            List PolylineOptionValue
            Map Tag PolylineOptionValue
          :examples $ []
          :schema $ quote UnionDef
        'PolylinePoint $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defenum PolylinePoint (:vertex quaternion.vector/V3 Number)
          :examples $ []
          :schema $ quote EnumDef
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
                fn-type $ Fn Number $ -> (List CurveVertex)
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
                  fn-type $ Fn (List PolylineVertex) (-> Unit)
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
                  fn-type $ Fn (List MarkedPolylineVertex) (-> Unit)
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
                settings $ .unwrap-or options $ lagopus.alias/empty-options
                n $ decode-map-as
                  .unwrap-or (get settings :n) (lagopus.alias/opt 20)
                  , 'Number
                unit $ decode-map-as
                  .unwrap-or (get settings :unit) (lagopus.alias/opt 20)
                  , 'Number
                w $ decode-map-as
                  .unwrap-or (get settings :width) (lagopus.alias/opt 1)
                  , 'Number
              group ({})
                comp-polylines-marked $ {}
                  :shader $ marked-polyline-opt $ inline-shader |axis
                  :writer $ marked-polyline-opt $ fn (write!)
                    fn-type $ Fn
                      Fn MarkedPolylineChunk $ -> Unit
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
            Option $ Map Tag lagopus.alias/OptionValue
            -> JsObject
            :features :io :state
            :open :decode
        'comp-curves $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-curves (options)
            let
                raw-curves $ match
                  present-option $ get options :curves
                  (:some value)
                    match value
                      (List xs)
                        map xs $ fn (c)
                          match c
                            (List ys) ys
                            _ $ raise "|Expected curve list"
                      _ $ raise "|Expected :curves list"
                  (:none) ([])
                curves $ map raw-curves normalize-curve
              object $ {}
                :shader $ match
                  present-option $ get options :shader
                  (:some value) value
                  (:none) (lagopus.alias/opt wgsl-curves)
                :topology $ match
                  present-option $ get options :topology
                  (:some value) value
                  (:none) (lagopus.alias/opt :triangle-list)
                :attrs-list $ lagopus.alias/opt $ [] (lagopus.alias/AttrShorthand :float32x3 :position) (lagopus.alias/AttrShorthand :uint32 :brush) (lagopus.alias/AttrShorthand :float32x3 :direction) (lagopus.alias/AttrShorthand :float32 :curve_ratio) (lagopus.alias/AttrShorthand :uint32 :color_index) (lagopus.alias/AttrShorthand :float32 :width)
                :data $ lagopus.alias/opt $ let
                    size $ .len curves
                  map-indexed curves $ fn (idx c)
                    map
                      build-curve-vertices c $ / idx size
                      fn (tri)
                        map tri $ fn (v)
                          fn-type $ Fn CurveVertex $ -> lagopus.alias/VertexRow
                          match v $
                            :vertex p b d r ci w
                            lagopus.alias/VertexRow :v6 p b d r ci w
          :examples $ []
          :schema $ quote $ Fn (Map Tag lagopus.alias/OptionValue) (-> JsObject) (:features :io :state) (:open :decode)
        'comp-polylines $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-polylines (options)
            let
                chunk-writer! $ get options :writer
                shader-val $ decode-map-as
                  match
                    present-option $ get options :shader
                    (:some value) value
                    (:none) (polyline-opt wgsl-polylines)
                  , 'String
                topology-val $ decode-map-as
                  match
                    present-option $ get options :topology
                    (:some value) value
                    (:none) (polyline-opt :triangle-list)
                  , 'Tag
                base-opts $ {}
                  :shader $ lagopus.alias/opt shader-val
                  :topology $ lagopus.alias/opt topology-val
                  :attrs-list $ lagopus.alias/opt $ [] (lagopus.alias/AttrShorthand :float32x3 :position) (lagopus.alias/AttrShorthand :uint32 :brush) (lagopus.alias/AttrShorthand :float32x3 :direction) (lagopus.alias/AttrShorthand :float32 :width)
                opts-with-params $ match (get options :get-params)
                  (:some v)
                    match v
                      (JsValue jv)
                        assoc base-opts :get-params $ lagopus.alias/opt jv
                      _ base-opts
                  (:none) base-opts
                final-opts $ match (get options :compute-options)
                  (:some v)
                    match v
                      (JsValue jv)
                        assoc opts-with-params :compute-options $ lagopus.alias/opt jv
                      _ opts-with-params
                  (:none) opts-with-params
              object-writer-with final-opts
                fn (write!)
                  fn-type $ Fn
                    Fn (List PolylineVertex) (-> Unit)
                    -> Unit
                  let
                      *prev $ ref $ assert-type None (Option PolylinePrevious)
                      collect! $ fn (p)
                        match p
                          (List xs)
                            &doseq (x xs)
                              emit-polyline-points *prev (decode-polyline-input x) write!
                          _ $ emit-polyline-points *prev (decode-polyline-input p) write!
                        , &unit
                    match (present-option chunk-writer!)
                      (:none) (eprintln "|expected polylines writer")
                      (:some writer)
                        match writer
                          (Fn f) (f collect!)
                          _ $ raise "|Expected polylines writer function"
                  , &unit
                , polylines-attribute
          :examples $ []
          :schema $ quote $ Fn (Map Tag PolylineOptionValue) (-> JsObject) (:features :io :state) (:open :decode)
        'comp-polylines-marked $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-polylines-marked (options)
            let
                chunk-writer! $ get options :writer
                shader-val $ decode-map-as
                  match
                    present-option $ get options :shader
                    (:some value) value
                    (:none) (marked-polyline-opt wgsl-polylines-marked)
                  , 'String
                topology-val $ decode-map-as
                  match
                    present-option $ get options :topology
                    (:some value) value
                    (:none) (marked-polyline-opt :triangle-list)
                  , 'Tag
                base-opts $ {}
                  :shader $ lagopus.alias/opt shader-val
                  :topology $ lagopus.alias/opt topology-val
                  :attrs-list $ lagopus.alias/opt $ [] (lagopus.alias/AttrShorthand :float32x3 :position) (lagopus.alias/AttrShorthand :uint32 :brush) (lagopus.alias/AttrShorthand :float32x3 :direction) (lagopus.alias/AttrShorthand :float32 :width) (lagopus.alias/AttrShorthand :float32 :mark)
                opts-with-params $ match (get options :get-params)
                  (:some v)
                    match v
                      (JsValue jv)
                        assoc base-opts :get-params $ lagopus.alias/opt jv
                      _ base-opts
                  (:none) base-opts
                final-opts $ match (get options :compute-options)
                  (:some v)
                    match v
                      (JsValue jv)
                        assoc opts-with-params :compute-options $ lagopus.alias/opt jv
                      _ opts-with-params
                  (:none) opts-with-params
              object-writer-with final-opts
                fn (write!)
                  fn-type $ Fn
                    Fn (List MarkedPolylineVertex) (-> Unit)
                    -> Unit
                  let
                      *prev $ ref $ assert-type None (Option MarkedPolylinePrevious)
                      collect! $ fn (p)
                        match p
                          (List xs)
                            &doseq (x xs)
                              emit-polyline-points-marked *prev (decode-marked-polyline-input x) write!
                          _ $ emit-polyline-points-marked *prev (decode-marked-polyline-input p) write!
                        , &unit
                    match (present-option chunk-writer!)
                      (:none) (eprintln "|expected polylines writer")
                      (:some writer)
                        match writer
                          (Fn f) (f collect!)
                          _ $ raise "|Expected polylines writer function"
                  , &unit
                , polylines-marked-attribute
          :examples $ []
          :schema $ quote $ Fn (Map Tag MarkedPolylineOptionValue) (-> JsObject) (:features :io :state) (:open :decode)
        'count-hex $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn count-hex (xs)
            -> xs
              map-indexed $ fn (idx v)
                * (if v 1 0) (pow 2 idx)
              reduce 0 &+
          :examples $ []
          :schema $ quote $ Fn (List Bool) (-> Number)
        'curve-position $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn curve-position (point)
            if (enum? point)
              if
                &= 7 $ &enum:count point
                match point
                  (:vertex pos _w _d _r _ci _w2) (point-v3 pos)
                  _ $ raise "|Expected :vertex curve point"
                match point
                  (:vertex pos _w) (point-v3 pos)
                  _ $ raise "|Expected :vertex curve point"
              point-v3 $ .unwrap $ get
                decode-map-as point $ Map Tag lagopus.alias/VertexAttribute
                , :position
          :examples $ []
          :schema $ quote $ Fn T (-> quaternion.vector/V3) (:generics T) (:open :decode)
        'curve-width $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn curve-width (point)
            if (enum? point)
              if
                &= 7 $ &enum:count point
                match point
                  (:vertex _pos w _d _r _ci _w2) (decode-map-as w Number)
                  _ 1
                match point
                  (:vertex _pos w)
                    decode-map-as
                      if (nil? w) 1 w
                      , Number
                  _ 1
              match
                get
                  decode-map-as point $ Map Tag lagopus.alias/VertexAttribute
                  , :width
                (:none) 1
                (:some width)
                  match width
                    (Number n) n
                    _ 1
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
        'marked-chunk $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn marked-chunk (v) v
          :examples $ []
          :schema $ quote $ Fn MarkedPolylineChunk (-> MarkedPolylineChunk)
        'marked-polyline-opt $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn marked-polyline-opt (v) v
          :examples $ []
          :schema $ quote $ Fn MarkedPolylineOptionValue (-> MarkedPolylineOptionValue)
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
        'polyline-opt $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn polyline-opt (v) v
          :examples $ []
          :schema $ quote $ Fn PolylineOptionValue (-> PolylineOptionValue)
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
    'lagopus.comp.optics-demos $ %{} 'FileEntry
      :defs $ {}
        '*scene-cache $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *scene-cache ({})
          :examples $ []
          :schema $ quote $ Ref (Map Tag JsObject)
        'all-hud-tabs $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def all-hud-tabs
            concat
              map optical-demos $ fn (spec)
                fn-type $ Fn OpticalDemoSpec $ -> HudTabItem
                hud-tab (:id spec) (:title spec) (:group spec)
              map classic-tab-ids $ fn (t)
                fn-type $ Fn Tag $ -> HudTabItem
                hud-tab t (to-string t) :classic
          :examples $ []
          :schema $ quote $ List HudTabItem
        'all-valid-tab-ids $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def all-valid-tab-ids
            map all-hud-tabs $ fn (item)
              fn-type $ Fn HudTabItem $ -> Tag
              :id item
          :examples $ []
          :schema $ quote $ List Tag
        'classic-tab-ids $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def classic-tab-ids ([] :control)
          :examples $ []
          :schema $ quote $ List Tag
        'clear-optical-cache! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn clear-optical-cache! () (dispose-all-scenes!)
            reset! *scene-cache $ {}
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :io :js-ffi :state)
        'find-optical-demo $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn find-optical-demo (tab) (find-demo optical-demos tab)
          :examples $ []
          :schema $ quote $ Fn Tag
            -> $ Option OpticalDemoSpec
        'get-or-create-optical-scene! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-or-create-optical-scene! (tab)
            match (get @*scene-cache tab)
              (:some cached) (Some cached)
              (:none)
                match (find-optical-demo tab)
                  (:none) None
                  (:some spec)
                    let
                        scene $ create-optical-demo! spec
                      swap! *scene-cache assoc tab scene
                      Some scene
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Tag
            -> $ Option JsObject
            :features :io :js-ffi :state
        'optical-demos $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def optical-demos
            []
              optical-demo :water-scatter "|散射水面" wgsl-water-scatter 32768 $ [] (param-spec :wave_amp "|波幅" 18.0 4.0 42.0 0.5) (param-spec :dispersion "|色散" 1.25 0.0 2.8 0.05) (param-spec :speed "|流速" 1.0 0.0 2.5 0.05) (param-spec :caustics "|焦散" 1.15 0.0 2.5 0.05)
              optical-demo :cyclone-sphere "|气旋球" wgsl-cyclone-sphere 48000 $ [] (param-spec :radius "|球半径" 92.0 45.0 140.0 1.0) (param-spec :dispersion "|色散" 1.35 0.0 2.8 0.05) (param-spec :speed "|转速" 1.0 0.0 2.5 0.05) (param-spec :bounces "|反射次数" 4.0 1.0 6.0 1.0)
              optical-demo :tyndall-beams "|丁达尔光束" wgsl-tyndall-beams 40000 $ [] (param-spec :beam_power "|光束强度" 1.35 0.2 3.0 0.05) (param-spec :prism_size "|棱镜尺寸" 56.0 20.0 110.0 1.0) (param-spec :speed "|流速" 1.0 0.0 2.5 0.05) (param-spec :dust_glow "|微尘辉光" 1.25 0.1 3.0 0.05)
              optical-demo :prism-chamber "|折反万象腔" wgsl-prism-chamber 40000 $ [] (param-spec :ior "|折射率" 1.54 1.08 2.2 0.02) (param-spec :dispersion "|色散" 1.35 0.0 2.8 0.05) (param-spec :speed "|流速" 1.0 0.0 2.5 0.05) (param-spec :bounces "|折反次数" 10.0 4.0 12.0 1.0)
              mesh-demo :crystal-sculpture "|晶雕色散" wgsl-crystal-sculpture 36000 140.0 $ [] (param-spec :ior "|折射率" 1.52 1.05 2.2 0.02) (param-spec :dispersion "|色散" 1.45 0.0 3.0 0.05) (param-spec :roughness "|磨砂度" 0.14 0.0 1.0 0.02) (param-spec :absorption "|厚度吸收" 1.0 0.0 3.0 0.05) (param-spec :speed "|流速" 1.0 0.0 2.5 0.05)
              mesh-demo :mesh-nebula "|雕塑星云流" wgsl-mesh-nebula 48000 140.0 $ [] (param-spec :disperse "|飘散度" 0.85 0.0 2.0 0.05) (param-spec :adhesion "|吸附力" 2.2 0.4 5.0 0.1) (param-spec :bloom "|星云辉光" 1.15 0.0 2.5 0.05) (param-spec :speed "|流速" 1.0 0.0 2.5 0.05)
              dsl-demo :dsl-kaleido-prism "|算子万花筒" 40000 $ recipe :kaleido-fold :apollonian-attract :dual-refract :prism-fire
              optical-demo :ribbon-prism "|立体光丝" wgsl-ribbon-prism 49152 $ [] (param-spec :ribbon_width "|丝带宽度" 1.15 0.3 2.8 0.05) (param-spec :turbulence "|湍流" 1.0 0.0 2.5 0.05) (param-spec :ior "|折射率" 1.48 1.05 2.2 0.02) (param-spec :dispersion "|色散" 1.35 0.0 2.8 0.05) (param-spec :speed "|流速" 1.0 0.0 2.5 0.05)
              optical-demo :lorenz-attractor "|洛伦兹吸引子" wgsl-lorenz-attractor 294912 $ [] (param-spec :sigma |Sigma 10.0 4.0 20.0 0.2) (param-spec :rho |Rho 28.0 14.0 42.0 0.5) (param-spec :beta |Beta 2.67 1.0 6.0 0.05) (param-spec :ribbon_width "|丝带宽度" 1.0 0.2 2.5 0.05) (param-spec :speed "|流速" 0.28 0.0 2.0 0.05) (param-spec :brightness "|亮度" 1.0 0.2 2.0 0.05)
              optical-demo :fractal-zoom "|无限分形" wgsl-fractal-zoom 16384 $ [] (param-spec :fractal_type "|分形类型" 0.0 0.0 3.0 1.0) (param-spec :zoom_depth "|缩放深度" 0.0 -2.0 120.0 0.05) (param-spec :auto_dive "|自动深潜" 0.18 -1.0 1.0 0.02) (param-spec :fold_morph "|折叠形变" 0.25 0.0 1.0 0.02) (param-spec :reflectivity "|镜面反射" 0.55 0.0 1.0 0.05) (param-spec :color_shift "|色谱偏移" 0.12 0.0 1.0 0.02)
              demo-spec :kleinian-limit "|克莱因极限群" :klein wgsl-kleinian-limit 16384 false 135.0 $ [] (param-spec :box_size "|晶格尺度" 0.92 0.65 1.35 0.02) (param-spec :klein_r "|克莱因实部" 1.88 1.65 2.05 0.01) (param-spec :klein_i "|克莱因虚部" 0.06 -0.25 0.25 0.01) (param-spec :color_shift "|色谱偏移" 0.0 0.0 1.0 0.02) (param-spec :speed "|流速" 0.85 0.0 2.5 0.05)
              demo-spec :apollonian-twist "|阿波罗尼扭结" :packing wgsl-apollonian-twist 16384 false 135.0 $ [] (param-spec :twist "|螺旋扭转" 0.72 -2.0 2.0 0.04) (param-spec :fold_scale "|反演倍率" 1.32 1.05 1.65 0.01) (param-spec :thickness "|壁厚" 0.65 0.1 2.0 0.05) (param-spec :iridescence "|薄膜虹彩" 1.0 0.0 2.0 0.05) (param-spec :speed "|流速" 0.85 0.0 2.5 0.05)
              demo-spec :hopf-fibration "|霍普夫纤维丛" :topo wgsl-hopf-fibration 49152 false 135.0 $ [] (param-spec :spread "|环面张角" 1.0 0.5 1.35 0.02) (param-spec :rot4d "|四维转速" 1.0 0.0 2.5 0.05) (param-spec :fiber_width "|纤维粗细" 1.0 0.4 2.5 0.05) (param-spec :color_shift "|色谱偏移" 0.0 0.0 1.0 0.02) (param-spec :speed "|流速" 0.85 0.0 2.5 0.05)
              demo-spec :gyroid-cathedral "|螺旋极小曲面" :minimal wgsl-gyroid-cathedral 16384 false 135.0 $ [] (param-spec :freq "|曲面频率" 1.0 0.5 2.2 0.05) (param-spec :filigree "|次级镂空" 0.75 0.0 1.6 0.05) (param-spec :wall_thick "|玉壁厚度" 0.85 0.25 1.8 0.05) (param-spec :subsurface "|玉石透光" 1.1 0.0 2.5 0.05) (param-spec :speed "|流速" 0.8 0.0 2.5 0.05)
              demo-spec :quantum-orbital "|量子电子云" :quantum wgsl-quantum-orbital 65536 false 135.0 $ [] (param-spec :orbital_mode "|轨道态" 1.0 0.0 3.0 0.05) (param-spec :auto_morph "|自动跃迁" 1.0 0.0 1.0 1.0) (param-spec :cloud_size "|粒子尺寸" 1.0 0.4 2.2 0.05) (param-spec :glow "|电子辉光" 1.15 0.3 2.5 0.05) (param-spec :speed "|演化速度" 0.9 0.0 2.5 0.05)
              demo-spec :quaternion-julia "|四元数朱利亚" :hyper4d wgsl-quaternion-julia 16384 false 135.0 $ [] (param-spec :morph "|四维形变" 1.0 0.0 1.8 0.05) (param-spec :slice_w "|四维切片" 0.12 -1.0 1.0 0.02) (param-spec :gloss "|釉面光泽" 1.0 0.2 2.0 0.05) (param-spec :speed "|流速" 0.8 0.0 2.5 0.05)
              demo-spec :blackhole-lens "|引力透镜黑洞" :relativ wgsl-blackhole-lens 24576 false 135.0 $ [] (param-spec :mass "|史瓦西半径" 1.0 0.5 1.6 0.02) (param-spec :doppler "|多普勒聚束" 1.0 0.0 1.8 0.05) (param-spec :disk_glow "|吸积盘辉光" 1.15 0.3 2.5 0.05) (param-spec :speed "|角速度" 0.9 0.0 2.5 0.05)
              demo-spec :curl-aurora "|旋度流体极光" :fluid wgsl-curl-aurora 65536 false 135.0 $ [] (param-spec :turb_freq "|涡旋频率" 1.0 0.4 2.4 0.05) (param-spec :curl_amp "|旋度强度" 1.0 0.3 2.2 0.05) (param-spec :streak "|流丝长度" 1.1 0.4 2.5 0.05) (param-spec :speed "|流速" 0.9 0.0 2.5 0.05)
              demo-spec :hyperbolic-dome "|双曲庞加莱穹顶" :non-euc wgsl-hyperbolic-dome 16384 false 135.0 $ [] (param-spec :curvature "|双曲曲率" 1.24 1.08 1.52 0.01) (param-spec :rib_width "|穹肋粗细" 1.0 0.4 2.2 0.05) (param-spec :speed "|转速" 0.8 0.0 2.5 0.05)
              demo-spec :apollonian-cathedral "|阿波罗尼圣殿穿越" :apol-vr wgsl-apollonian-cathedral 16384 false 135.0 $ [] (param-spec :fold_scale "|反演倍率" 1.38 1.10 1.72 0.01) (param-spec :twist "|穹顶扭转" 1.0 -2.0 2.0 0.05) (param-spec :morph "|结构呼吸" 1.0 0.0 2.0 0.05) (param-spec :glow "|光脉辉光" 1.15 0.2 2.5 0.05) (param-spec :speed "|穿行速度" 0.75 0.0 2.5 0.05)
              demo-spec :kaliset-sanctuary "|卡利集异星圣域" :kaliset wgsl-kaliset-sanctuary 16384 false 135.0 $ [] (param-spec :kali_x "|折迭X" 0.82 0.45 1.25 0.01) (param-spec :kali_y "|折迭Y" 0.74 0.45 1.25 0.01) (param-spec :kali_z "|折迭Z" 0.92 0.50 1.35 0.01) (param-spec :fold_angle "|旋转折角" 0.42 0.0 1.4 0.02) (param-spec :glow "|晶缝辉光" 1.15 0.2 2.5 0.05) (param-spec :speed "|穿行速度" 0.75 0.0 2.5 0.05)
              demo-spec :mandelbox-vault "|曼德盒穹廊穿越" :kifs-vr wgsl-mandelbox-vault 16384 false 135.0 $ [] (param-spec :box_scale "|盒折缩放" 2.18 1.75 2.65 0.02) (param-spec :min_r2 "|球折内径" 0.26 0.12 0.65 0.01) (param-spec :morph "|穹拱形变" 1.0 0.0 2.0 0.05) (param-spec :speed "|穿行速度" 0.75 0.0 2.5 0.05)
              demo-spec :dyson-orb-360 "|戴森球穹顶 360" :vr360-sf wgsl-dyson-orb-360 32768 false 135.0 $ [] (param-spec :lattice_density "|穹壳密格" 1.0 0.5 2.0 0.05) (param-spec :ring_scale "|星环尺度" 1.0 0.6 1.8 0.05) (param-spec :glow "|星核辉光" 1.15 0.3 2.4 0.05) (param-spec :speed "|环流速度" 0.75 0.0 2.5 0.05)
              demo-spec :biolum-abyss-360 "|荧光深海穹 360" :vr360-bio wgsl-biolum-abyss-360 32768 false 135.0 $ [] (param-spec :coral_freq "|珊瑚频率" 1.0 0.5 2.0 0.05) (param-spec :buoyancy "|浮游升力" 1.0 0.0 2.5 0.05) (param-spec :biolum "|荧光强度" 1.2 0.3 2.5 0.05) (param-spec :speed "|洋流速度" 0.75 0.0 2.5 0.05)
              demo-spec :mirror-lattice-360 "|全景晶镜阵 360" :vr360-3d wgsl-mirror-lattice-360 24576 false 135.0 $ [] (param-spec :twist "|晶格扭转" 0.35 -1.5 1.5 0.03) (param-spec :strut "|晶柱粗细" 1.0 0.5 1.8 0.05) (param-spec :prism "|色散强度" 1.15 0.2 2.4 0.05) (param-spec :speed "|演进速度" 0.75 0.0 2.5 0.05)
              demo-spec :menger-tunnel "|门格尔海绵圣廊" :st-vr180 wgsl-menger-tunnel 16384 false 135.0 $ [] (param-spec :twist "|廊道扭转" 1.0 -2.0 2.0 0.05) (param-spec :carve "|通道宽幅" 1.0 0.6 1.5 0.05) (param-spec :glow "|光柱辉光" 1.15 0.2 2.5 0.05) (param-spec :speed "|穿行速度" 0.8 0.0 2.5 0.05)
              demo-spec :sierpinski-vault "|谢尔宾斯基八面体穹" :st-vr180 wgsl-sierpinski-vault 16384 false 135.0 $ [] (param-spec :fold_angle "|折迭旋角" 0.28 0.0 1.2 0.02) (param-spec :scale "|分形倍率" 1.88 1.55 2.15 0.02) (param-spec :glow "|晶穹辉光" 1.15 0.2 2.5 0.05) (param-spec :speed "|穿行速度" 0.8 0.0 2.5 0.05)
              demo-spec :schottky-arch "|伪克莱因大理石拱廊" :st-vr180 wgsl-schottky-arch 16384 false 135.0 $ [] (param-spec :csize "|球反演尺度" 1.08 0.82 1.38 0.02) (param-spec :morph "|拱廊呼吸" 1.0 0.0 2.0 0.05) (param-spec :glow "|金辉强度" 1.15 0.2 2.5 0.05) (param-spec :speed "|穿行速度" 0.8 0.0 2.5 0.05)
              demo-spec :truchet-tubes "|特鲁谢霓虹管网" :st-vr180 wgsl-truchet-tubes 16384 false 135.0 $ [] (param-spec :tube_r "|管径粗细" 1.0 0.5 1.8 0.05) (param-spec :twist "|空间螺旋" 1.0 -2.0 2.0 0.05) (param-spec :neon "|霓虹辉光" 1.2 0.2 2.5 0.05) (param-spec :speed "|穿行速度" 0.85 0.0 2.5 0.05)
              demo-spec :voronoi-cavern "|沃罗诺伊晶洞" :st-vr180 wgsl-voronoi-cavern 16384 false 135.0 $ [] (param-spec :cell_freq "|晶胞密度" 1.0 0.5 1.8 0.05) (param-spec :vein_glow "|矿脉辉光" 1.25 0.2 2.5 0.05) (param-spec :carve "|洞道宽度" 1.0 0.65 1.4 0.05) (param-spec :speed "|穿行速度" 0.8 0.0 2.5 0.05)
              demo-spec :gyroid-reef "|极小曲面珊瑚峡谷" :st-vr180 wgsl-gyroid-reef 16384 false 135.0 $ [] (param-spec :freq "|珊瑚频率" 1.0 0.5 1.8 0.05) (param-spec :caustics "|焦散光幕" 1.2 0.2 2.5 0.05) (param-spec :glow "|水光辉度" 1.1 0.2 2.5 0.05) (param-spec :speed "|穿行速度" 0.8 0.0 2.5 0.05)
              demo-spec :nebula-flight "|星云体积光飞行" :st-vr180 wgsl-nebula-flight 32768 false 135.0 $ [] (param-spec :density "|星云密度" 1.0 0.4 2.0 0.05) (param-spec :swirl "|旋臂扭转" 1.0 -2.0 2.0 0.05) (param-spec :glow "|星云辉光" 1.2 0.3 2.5 0.05) (param-spec :speed "|航行速度" 0.85 0.0 2.5 0.05)
              demo-spec :escher-lattice "|埃舍尔螺旋回廊" :st-vr180 wgsl-escher-lattice 16384 false 135.0 $ [] (param-spec :twist "|回廊扭转" 1.0 -2.0 2.0 0.05) (param-spec :arch "|拱门张度" 1.0 0.6 1.4 0.05) (param-spec :glow "|灯火辉光" 1.2 0.2 2.5 0.05) (param-spec :speed "|穿行速度" 0.8 0.0 2.5 0.05)
              demo-spec :circuit-trench "|赛博分形电路峡谷" :st-vr180 wgsl-circuit-trench 24576 false 135.0 $ [] (param-spec :fold "|折迭尺度" 1.0 0.7 1.35 0.02) (param-spec :trace "|电路光迹" 1.25 0.2 2.5 0.05) (param-spec :glow "|霓虹辉度" 1.2 0.2 2.5 0.05) (param-spec :speed "|穿行速度" 0.85 0.0 2.5 0.05)
              demo-spec :cathedral-glass-vr "|哥特彩窗光殿 VR180" :orig-180 wgsl-cathedral-glass-vr 16384 false 135.0 $ [] (param-spec :glass_glow "|彩窗亮度" 1.25 0.3 2.4 0.05) (param-spec :sunbeams "|光柱强度" 1.2 0.2 2.5 0.05) (param-spec :speed "|漫步速度" 0.75 0.0 2.5 0.05)
              demo-spec :torii-lantern-vr "|千本鸟居浮灯 VR180" :orig-180 wgsl-torii-lantern-vr 16384 false 135.0 $ [] (param-spec :curve "|长廊曲度" 1.0 0.0 2.0 0.05) (param-spec :lantern "|灯火辉光" 1.2 0.3 2.5 0.05) (param-spec :speed "|穿行速度" 0.75 0.0 2.5 0.05)
              demo-spec :bamboo-mist-vr "|翠竹晨雾光林 VR180" :orig-180 wgsl-bamboo-mist-vr 16384 false 135.0 $ [] (param-spec :density "|竹林密度" 1.0 0.5 1.8 0.05) (param-spec :breeze "|清风摇曳" 1.0 0.0 2.5 0.05) (param-spec :mist "|晨雾丁达尔" 1.15 0.3 2.4 0.05) (param-spec :speed "|漫步速度" 0.75 0.0 2.5 0.05)
              demo-spec :kinetic-orrery-vr "|黄金浑天仪星穹 VR180" :orig-180 wgsl-kinetic-orrery-vr 24576 false 135.0 $ [] (param-spec :ring_scale "|星环尺度" 1.0 0.6 1.6 0.05) (param-spec :glow "|星核辉光" 1.2 0.3 2.5 0.05) (param-spec :speed "|运转速度" 0.8 0.0 2.5 0.05)
              demo-spec :jellyfish-bloom-vr "|深海发光水母群 VR180" :orig-180 wgsl-jellyfish-bloom-vr 24576 false 135.0 $ [] (param-spec :pulse "|伞膜律动" 1.0 0.3 2.2 0.05) (param-spec :biolum "|荧光强度" 1.25 0.3 2.5 0.05) (param-spec :speed "|漂游速度" 0.75 0.0 2.5 0.05)
              demo-spec :christmas-plaza-vr "|百米圣诞树广场 VR" :orig-180 wgsl-christmas-plaza-vr 32768 false 135.0 $ [] (param-spec :lights "|灯火辉度" 1.25 0.3 2.5 0.05) (param-spec :ornaments "|挂饰尺度" 1.0 0.6 1.5 0.05) (param-spec :detail "|松针精度" 1.0 0.2 1.8 0.05) (param-spec :snow "|冬雪飘落" 1.0 0.0 2.5 0.05) (param-spec :speed "|漫步速度" 1.0 0.0 2.5 0.05)
              demo-spec :christmas-plaza-202m-vr "|202.7米巨型圣诞树 VR" :orig-180 wgsl-christmas-plaza-202m-vr 32768 false 135.0 $ [] (param-spec :lights "|灯火辉度" 1.25 0.3 2.5 0.05) (param-spec :ornaments "|挂饰尺度" 1.0 0.6 1.5 0.05) (param-spec :detail "|松针精度" 1.0 0.2 1.8 0.05) (param-spec :snow "|冬雪飘落" 1.0 0.0 2.5 0.05) (param-spec :speed "|漫步速度" 1.0 0.0 2.5 0.05)
              demo-spec :xianxia-sword-array-vr "|七十二飞剑诛魔剑阵 VR" :orig-180 wgsl-xianxia-sword-array-vr 1536 false 135.0 $ [] (param-spec :tactic "|剑诀模式" 0.0 0.0 8.0 1.0) (param-spec :qi_glow "|剑光亮度" 1.05 0.3 2.2 0.05) (param-spec :split "|分光数量" 1.0 0.0 2.0 0.05) (param-spec :giant "|巨剑尺度" 1.0 0.6 1.5 0.05) (param-spec :speed "|御剑速度" 1.0 0.0 2.5 0.05)
              demo-spec :celestial-star-palace-vr "|云海天宫·周天星斗大阵 VR" :orig-180 wgsl-celestial-star-palace-vr 1536 false 135.0 $ [] (param-spec :tactic "|巡礼分镜" 0.0 0.0 5.0 1.0) (param-spec :star_glow "|星辉亮度" 1.05 0.3 2.2 0.05) (param-spec :beat_pulse "|音律脉动" 1.0 0.0 2.0 0.05) (param-spec :ring_scale "|浑天尺度" 1.0 0.6 1.5 0.05) (param-spec :speed "|演化速度" 1.0 0.0 2.5 0.05)
              demo-spec :oneill-ringworld-dock-vr "|星环船坞·奥尼尔深空巨构 VR" :orig-180 wgsl-oneill-ringworld-dock-vr 1536 false 135.0 $ [] (param-spec :tactic "|航段分镜" 0.0 0.0 5.0 1.0) (param-spec :fleet_glow "|舰灯亮度" 1.05 0.3 2.2 0.05) (param-spec :beat_pulse "|信标节拍" 1.0 0.0 2.0 0.05) (param-spec :spin_rate "|巨构自转" 1.0 0.2 2.2 0.05) (param-spec :speed "|航行速度" 1.0 0.0 2.5 0.05)
              demo-spec :spatial-cards-showcase-vr "|空间魔方与多态公式卡片工坊 VR" :orig-180 wgsl-spatial-cards-showcase-vr 64 false 135.0 $ [] (param-spec :card_mode "|卡片布局主题" 0.0 0.0 3.0 1.0) (param-spec :card_scale "|卡片尺寸" 1.0 0.6 1.5 0.05) (param-spec :glass_opacity "|毛玻璃不透明度" 0.88 0.35 1.0 0.05) (param-spec :leader_glow "|三维引线亮度" 1.0 0.0 1.5 0.05) (param-spec :speed "|公式演示速度" 1.0 0.0 2.5 0.05)
              demo-spec :hyper-knot-geodesics-vr "|四维六百胞体·纽结流光阵 VR" :highdim wgsl-hyper-knot-geodesics-vr 1536 false 135.0 $ [] (param-spec :tactic "|拓扑流形" 0.0 0.0 5.0 1.0) (param-spec :shuttle_glow "|晶梭亮度" 1.05 0.3 2.2 0.05) (param-spec :beat_pulse "|节拍共振" 1.0 0.0 2.0 0.05) (param-spec :knot_scale "|流形尺度" 1.0 0.6 1.5 0.05) (param-spec :speed "|测地流速" 1.0 0.0 2.5 0.05)
              demo-spec :calabi-yau-quintic "|六维卡拉比-丘流形" :highdim wgsl-calabi-yau-quintic 32768 false 135.0 $ [] (param-spec :degree "|流形阶数" 5.0 3.0 7.0 1.0) (param-spec :rot6d "|六维旋速" 1.0 0.0 2.5 0.05) (param-spec :filigree "|全纯镂空" 0.85 0.0 2.0 0.05) (param-spec :glow "|金脉辉光" 1.2 0.3 2.5 0.05) (param-spec :speed "|演化速度" 0.85 0.0 2.5 0.05)
              demo-spec :polytope-120cell "|四维正一百二十胞体" :highdim wgsl-polytope-120cell 32768 false 135.0 $ [] (param-spec :tube "|棱架粗细" 1.0 0.4 2.2 0.05) (param-spec :membrane "|胞膜虹彩" 0.65 0.0 1.5 0.05) (param-spec :rot4d "|四维等倾旋" 1.0 0.0 2.5 0.05) (param-spec :glow "|晶顶辉光" 1.2 0.3 2.5 0.05) (param-spec :speed "|演化速度" 0.85 0.0 2.5 0.05)
              demo-spec :e8-gosset-lattice "|八维 E8 李群晶格" :highdim wgsl-e8-gosset-lattice 49152 false 135.0 $ [] (param-spec :shell "|晶球半径" 1.0 0.6 1.5 0.05) (param-spec :strut "|根系棱宽" 1.0 0.5 1.8 0.05) (param-spec :rot8d "|八维平面旋" 1.0 0.0 2.5 0.05) (param-spec :glow "|根点辉光" 1.2 0.3 2.5 0.05) (param-spec :speed "|演化速度" 0.85 0.0 2.5 0.05)
              demo-spec :clifford-duoprism "|四维克利福德双环" :highdim wgsl-clifford-duoprism 32768 false 135.0 $ [] (param-spec :shells "|嵌套层数" 3.0 2.0 5.0 1.0) (param-spec :filigree "|斜航镂空" 1.0 0.2 1.8 0.05) (param-spec :rot4d "|四维翻转" 1.0 0.0 2.5 0.05) (param-spec :glow "|釉面辉光" 1.15 0.3 2.5 0.05) (param-spec :speed "|演化速度" 0.85 0.0 2.5 0.05)
              demo-spec :hyperbolic-4d-honeycomb "|闵氏四维双曲蜂巢" :highdim wgsl-hyperbolic-4d-honeycomb 24576 false 135.0 $ [] (param-spec :aperture "|穹拱柱宽" 1.0 0.5 1.8 0.05) (param-spec :curvature "|洛伦兹曲率" 1.0 0.88 1.18 0.01) (param-spec :glow "|视界辉光" 1.2 0.3 2.5 0.05) (param-spec :speed "|推进速度" 0.85 0.0 2.5 0.05)
              demo-spec :riemann-minimal-helicoid "|四维极小曲面花萼" :highdim wgsl-riemann-minimal-helicoid 32768 false 135.0 $ [] (param-spec :bonnet "|Bonnet相变" 1.0 0.0 2.5 0.05) (param-spec :genus "|亏格密度" 1.0 0.6 1.7 0.05) (param-spec :iridescence "|琉璃虹彩" 1.15 0.0 2.2 0.05) (param-spec :glow "|玉质透光" 1.15 0.3 2.5 0.05) (param-spec :speed "|演化速度" 0.85 0.0 2.5 0.05)
          :examples $ []
          :schema $ quote $ List OpticalDemoSpec
        'optical-tab? $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn optical-tab? (tab)
            match (find-optical-demo tab)
              (:some _) true
              (:none) false
          :examples $ []
          :schema $ quote $ Fn Tag (-> Bool)
        'wgsl-apollonian-cathedral $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-apollonian-cathedral (inline-shader |demo-apollonian-cathedral)
          :examples $ []
          :schema $ quote String
        'wgsl-apollonian-twist $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-apollonian-twist (inline-shader |demo-apollonian-twist)
          :examples $ []
          :schema $ quote String
        'wgsl-bamboo-mist-vr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-bamboo-mist-vr (inline-shader |demo-bamboo-mist-vr)
          :examples $ []
          :schema $ quote String
        'wgsl-biolum-abyss-360 $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-biolum-abyss-360 (inline-shader |demo-biolum-abyss-360)
          :examples $ []
          :schema $ quote String
        'wgsl-blackhole-lens $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-blackhole-lens (inline-shader |demo-blackhole-lens)
          :examples $ []
          :schema $ quote String
        'wgsl-calabi-yau-quintic $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-calabi-yau-quintic (inline-shader |demo-calabi-yau-quintic)
          :examples $ []
          :schema $ quote String
        'wgsl-cathedral-glass-vr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-cathedral-glass-vr (inline-shader |demo-cathedral-glass-vr)
          :examples $ []
          :schema $ quote String
        'wgsl-celestial-star-palace-vr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-celestial-star-palace-vr (inline-shader |demo-celestial-star-palace-vr)
          :examples $ []
          :schema $ quote String
        'wgsl-christmas-plaza-202m-vr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-christmas-plaza-202m-vr (inline-shader |demo-christmas-plaza-202m-vr)
          :examples $ []
          :schema $ quote String
        'wgsl-christmas-plaza-vr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-christmas-plaza-vr (inline-shader |demo-christmas-plaza-vr)
          :examples $ []
          :schema $ quote String
        'wgsl-circuit-trench $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-circuit-trench (inline-shader |demo-circuit-trench)
          :examples $ []
          :schema $ quote String
        'wgsl-clifford-duoprism $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-clifford-duoprism (inline-shader |demo-clifford-duoprism)
          :examples $ []
          :schema $ quote String
        'wgsl-crystal-sculpture $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-crystal-sculpture (inline-shader |demo-crystal-sculpture)
          :examples $ []
          :schema $ quote String
        'wgsl-curl-aurora $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-curl-aurora (inline-shader |demo-curl-aurora)
          :examples $ []
          :schema $ quote String
        'wgsl-cyclone-sphere $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-cyclone-sphere (inline-shader |demo-cyclone-sphere)
          :examples $ []
          :schema $ quote String
        'wgsl-dyson-orb-360 $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-dyson-orb-360 (inline-shader |demo-dyson-orb-360)
          :examples $ []
          :schema $ quote String
        'wgsl-e8-gosset-lattice $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-e8-gosset-lattice (inline-shader |demo-e8-gosset-lattice)
          :examples $ []
          :schema $ quote String
        'wgsl-escher-lattice $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-escher-lattice (inline-shader |demo-escher-lattice)
          :examples $ []
          :schema $ quote String
        'wgsl-fractal-zoom $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-fractal-zoom (inline-shader |demo-fractal-zoom)
          :examples $ []
          :schema $ quote String
        'wgsl-gyroid-cathedral $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-gyroid-cathedral (inline-shader |demo-gyroid-cathedral)
          :examples $ []
          :schema $ quote String
        'wgsl-gyroid-reef $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-gyroid-reef (inline-shader |demo-gyroid-reef)
          :examples $ []
          :schema $ quote String
        'wgsl-hopf-fibration $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-hopf-fibration (inline-shader |demo-hopf-fibration)
          :examples $ []
          :schema $ quote String
        'wgsl-hyper-knot-geodesics-vr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-hyper-knot-geodesics-vr (inline-shader |demo-hyper-knot-geodesics-vr)
          :examples $ []
          :schema $ quote String
        'wgsl-hyperbolic-4d-honeycomb $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-hyperbolic-4d-honeycomb (inline-shader |demo-hyperbolic-4d-honeycomb)
          :examples $ []
          :schema $ quote String
        'wgsl-hyperbolic-dome $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-hyperbolic-dome (inline-shader |demo-hyperbolic-dome)
          :examples $ []
          :schema $ quote String
        'wgsl-jellyfish-bloom-vr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-jellyfish-bloom-vr (inline-shader |demo-jellyfish-bloom-vr)
          :examples $ []
          :schema $ quote String
        'wgsl-kaliset-sanctuary $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-kaliset-sanctuary (inline-shader |demo-kaliset-sanctuary)
          :examples $ []
          :schema $ quote String
        'wgsl-kinetic-orrery-vr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-kinetic-orrery-vr (inline-shader |demo-kinetic-orrery-vr)
          :examples $ []
          :schema $ quote String
        'wgsl-kleinian-limit $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-kleinian-limit (inline-shader |demo-kleinian-limit)
          :examples $ []
          :schema $ quote String
        'wgsl-lorenz-attractor $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-lorenz-attractor (inline-shader |demo-lorenz-attractor)
          :examples $ []
          :schema $ quote String
        'wgsl-mandelbox-vault $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-mandelbox-vault (inline-shader |demo-mandelbox-vault)
          :examples $ []
          :schema $ quote String
        'wgsl-menger-tunnel $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-menger-tunnel (inline-shader |demo-menger-tunnel)
          :examples $ []
          :schema $ quote String
        'wgsl-mesh-nebula $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-mesh-nebula (inline-shader |demo-mesh-nebula)
          :examples $ []
          :schema $ quote String
        'wgsl-mirror-lattice-360 $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-mirror-lattice-360 (inline-shader |demo-mirror-lattice-360)
          :examples $ []
          :schema $ quote String
        'wgsl-nebula-flight $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-nebula-flight (inline-shader |demo-nebula-flight)
          :examples $ []
          :schema $ quote String
        'wgsl-oneill-ringworld-dock-vr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-oneill-ringworld-dock-vr (inline-shader |demo-oneill-ringworld-dock-vr)
          :examples $ []
          :schema $ quote String
        'wgsl-polytope-120cell $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-polytope-120cell (inline-shader |demo-polytope-120cell)
          :examples $ []
          :schema $ quote String
        'wgsl-prism-chamber $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-prism-chamber (inline-shader |demo-prism-chamber)
          :examples $ []
          :schema $ quote String
        'wgsl-quantum-orbital $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-quantum-orbital (inline-shader |demo-quantum-orbital)
          :examples $ []
          :schema $ quote String
        'wgsl-quaternion-julia $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-quaternion-julia (inline-shader |demo-quaternion-julia)
          :examples $ []
          :schema $ quote String
        'wgsl-ribbon-prism $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-ribbon-prism (inline-shader |demo-ribbon-prism)
          :examples $ []
          :schema $ quote String
        'wgsl-riemann-minimal-helicoid $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-riemann-minimal-helicoid (inline-shader |demo-riemann-minimal-helicoid)
          :examples $ []
          :schema $ quote String
        'wgsl-schottky-arch $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-schottky-arch (inline-shader |demo-schottky-arch)
          :examples $ []
          :schema $ quote String
        'wgsl-sierpinski-vault $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-sierpinski-vault (inline-shader |demo-sierpinski-vault)
          :examples $ []
          :schema $ quote String
        'wgsl-spatial-cards-showcase-vr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-spatial-cards-showcase-vr (inline-shader |demo-spatial-cards-showcase-vr)
          :examples $ []
          :schema $ quote String
        'wgsl-torii-lantern-vr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-torii-lantern-vr (inline-shader |demo-torii-lantern-vr)
          :examples $ []
          :schema $ quote String
        'wgsl-truchet-tubes $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-truchet-tubes (inline-shader |demo-truchet-tubes)
          :examples $ []
          :schema $ quote String
        'wgsl-tyndall-beams $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-tyndall-beams (inline-shader |demo-tyndall-beams)
          :examples $ []
          :schema $ quote String
        'wgsl-voronoi-cavern $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-voronoi-cavern (inline-shader |demo-voronoi-cavern)
          :examples $ []
          :schema $ quote String
        'wgsl-water-scatter $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-water-scatter (inline-shader |demo-water-scatter)
          :examples $ []
          :schema $ quote String
        'wgsl-xianxia-sword-array-vr $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-xianxia-sword-array-vr (inline-shader |demo-xianxia-sword-array-vr)
          :examples $ []
          :schema $ quote String
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.comp.optics-demos
          :require
            lagopus.config :refer $ inline-shader
            lagopus.optics :refer $ ParamSpec OpticalDemoSpec HudTabItem param-spec demo-spec optical-demo mesh-demo hud-tab find-demo create-optical-demo! dispose-all-scenes!
            lagopus.dsl :refer $ recipe dsl-demo
    'lagopus.comp.plate $ %{} 'FileEntry
      :defs $ {}
        'PlateOptionValue $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion PlateOptionValue Bool Number String Tag quaternion.vector/V3
            Fn quaternion.vector/V3 $ -> quaternion.vector/V3
            List PlateOptionValue
            Map Tag PlateOptionValue
          :examples $ []
          :schema $ quote UnionDef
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
                  (:none)
                    plate-opt $ v3 0 0 0
                x-direction $ lagopus.math/require-v3 $ match
                  present-option $ get options :x-direction
                  (:some value) value
                  (:none)
                    plate-opt $ v3 1 0 0
                y-direction $ lagopus.math/require-v3 $ match
                  present-option $ get options :y-direction
                  (:some value) value
                  (:none)
                    plate-opt $ v3 0 1 0
                radius $ decode-map-as
                  match
                    present-option $ get options :radius
                    (:some value) value
                    (:none) (plate-opt 80)
                  , 'Number
                iteration $ decode-map-as
                  match
                    present-option $ get options :iteration
                    (:some value) value
                    (:none) (plate-opt 4)
                  , 'Number
                color $ decode-map-as
                  match
                    present-option $ get options :color
                    (:some value) value
                    (:none)
                      plate-opt $ [] 0.6 0.8 0.76
                  List Number
                *counter $ ref 0
                r-unit $ / radius iteration
                transformer $ match
                  present-option $ get options :transformer
                  (:some value)
                    match value
                      (Fn f) f
                      _ $ raise |Expected-plate-transformer-function
                  (:none)
                    fn (v)
                      fn-type $ Fn quaternion.vector/V3 $ -> quaternion.vector/V3
                      , v
                chromatism $ decode-map-as
                  match
                    present-option $ get options :chromatism
                    (:some value) value
                    (:none) (plate-opt 0.1)
                  , 'Number
                shader-val $ decode-map-as
                  match
                    present-option $ get options :shader
                    (:some value) value
                    (:none) (plate-opt wgsl-plate)
                  , 'String
                topology-val $ decode-map-as
                  match
                    present-option $ get options :topology
                    (:some value) value
                    (:none) (plate-opt :triangle-list)
                  , 'Tag
              object $ {}
                :shader $ lagopus.alias/opt shader-val
                :topology $ lagopus.alias/opt topology-val
                :attrs-list $ lagopus.alias/opt $ [] (lagopus.alias/AttrShorthand :float32x3 :position) (lagopus.alias/AttrShorthand :uint32 :idx)
                :data $ lagopus.alias/opt $ map (range 6)
                  fn (section-idx)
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
                          fn-type $ Fn (List Number) (-> quaternion.vector/V3)
                          let
                              ratio $ calc-ratio p
                            &v+ base $ transformer $ &v+
                              v-scale unit-x $ * ratio $ .unwrap (nth p 0)
                              v-scale unit-y $ * ratio $ .unwrap (nth p 1)
                      map (range iteration)
                        fn (idx)
                          map
                            range $ - iteration idx
                            fn (j)
                              fn-type $ Fn Number $ -> (List lagopus.alias/IndexedMesh)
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
                :get-params $ lagopus.alias/opt $ fn ()
                  fn-type $ Fn (-> JsValue) (:features :js-ffi)
                  js-value:from $ calcit.js/to-js-data $ .append color chromatism
          :examples $ []
          :schema $ quote $ Fn (Map Tag PlateOptionValue) (-> JsObject) (:features :io :js-ffi :state) (:open :decode)
        'plate-opt $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn plate-opt (v) v
          :examples $ []
          :schema $ quote $ Fn PlateOptionValue (-> PlateOptionValue)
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
                fn-type $ Fn Number $ -> Unit
                swap! positions append n
                , &unit
              lagopus.alias/collect-from-records! subdivided :idx 1 $ fn (n)
                fn-type $ Fn Number $ -> Unit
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
                    (:none) 80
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
                  (:none) (lagopus.alias/opt wgsl-sphere)
                :topology $ match
                  present-option $ get options :topology
                  (:some value) value
                  (:none) (lagopus.alias/opt :triangle-list)
                :attrs-list $ lagopus.alias/opt $ [] (lagopus.alias/AttrShorthand :float32x3 :position) (lagopus.alias/AttrShorthand :uint32 :idx)
                :data $ lagopus.alias/opt $ map unit-triangles
                  fn (xs)
                    build-sphere-triangles base radius iteration *counter
                      .unwrap $ nth xs 0
                      .unwrap $ nth xs 1
                      .unwrap $ nth xs 2
                :get-params $ lagopus.alias/opt $ fn ()
                  fn-type $ Fn (-> JsValue) (:features :js-ffi)
                  js-value:from $ calcit.js/to-js-data $ .append color 1
          :examples $ []
          :schema $ quote $ Fn (Map Tag lagopus.alias/OptionValue) (-> JsObject) (:features :io :js-ffi :state)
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
                      lagopus.alias/opt $ [] $ [] 0 0 0 100
                  List $ List Number
              lagopus.alias/object-writer-with
                {}
                  :shader $ lagopus.alias/opt wgsl-bubbles
                  :topology $ lagopus.alias/opt :line-list
                  :attrs-list $ lagopus.alias/opt $ [] (lagopus.alias/AttrShorthand :float32x3 :position) (lagopus.alias/AttrShorthand :float32x2 :arm) (lagopus.alias/AttrShorthand :float32 :radian)
                fn (write!)
                  fn-type $ Fn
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
          :schema $ quote $ Fn (Map Tag lagopus.alias/OptionValue) (-> JsObject) (:features :io :state) (:open :decode)
        'comp-spots $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-spots (options)
            let
                raw-points $ match
                  present-option $ get options :points
                  (:some value)
                    match value
                      (List xs) xs
                      _ $ raise "|Expected List in :points"
                  (:none) ([])
                points $ map raw-points lagopus.alias/decode-vertex-attribute
                color $ lagopus.alias/decode-vertex-attribute $ match
                  present-option $ get options :color
                  (:some value) value
                  (:none)
                    lagopus.alias/opt $ [] 0.8 0.8 1
                radius $ decode-map-as
                  match
                    present-option $ get options :radius
                    (:some value) value
                    (:none) (lagopus.alias/opt 12)
                  , 'Number
                shift $ decode-map-as
                  match
                    present-option $ get options :shift
                    (:some value) value
                    (:none) (lagopus.alias/opt 40)
                  , 'Number
                vertex-count $ &max 3 $ decode-map-as
                  match
                    present-option $ get options :vertex-count
                    (:some value) value
                    (:none) (lagopus.alias/opt 8)
                  , 'Number
              object $ {}
                :shader $ match
                  present-option $ get options :shader
                  (:some value) value
                  (:none) (lagopus.alias/opt wgsl-spots)
                :topology $ match
                  present-option $ get options :topology
                  (:some value) value
                  (:none) (lagopus.alias/opt :triangle-list)
                :attrs-list $ lagopus.alias/opt $ [] (lagopus.alias/AttrShorthand :float32x3 :base) (lagopus.alias/AttrShorthand :float32x3 :color) (lagopus.alias/AttrShorthand :float32 :radius) (lagopus.alias/AttrShorthand :uint32 :vertex-count) (lagopus.alias/AttrShorthand :uint32 :angle-idx) (lagopus.alias/AttrShorthand :float32 :shift) (lagopus.alias/AttrShorthand :uint32 :spot-idx)
                :data $ lagopus.alias/opt $ map-indexed points
                  fn (spot-idx base)
                    map
                      range $ - vertex-count 2
                      fn (angle-idx)
                        fn-type $ Fn Number $ -> (List lagopus.alias/VertexRow)
                        []
                          lagopus.alias/VertexRow :v7 base color radius vertex-count 0 shift spot-idx
                          lagopus.alias/VertexRow :v7 base color radius vertex-count (+ 1 angle-idx) shift spot-idx
                          lagopus.alias/VertexRow :v7 base color radius vertex-count (+ 2 angle-idx) shift spot-idx
          :examples $ []
          :schema $ quote $ Fn (Map Tag lagopus.alias/OptionValue) (-> JsObject) (:features :io :state) (:open :decode)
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
                    (:none)
                      lagopus.alias/opt $ [] 0x1111
                  List Number
                position $ lagopus.math/require-v3 $ match
                  present-option $ get props :position
                  (:some value) value
                  (:none)
                    lagopus.alias/opt $ v3 0 0 0
                size $ decode-map-as
                  match
                    present-option $ get props :size
                    (:some value) value
                    (:none) (lagopus.alias/opt 24)
                  , 'Number
                gap 4
                s0 $ * 0.1 size
              group ({})
                object $ .merge
                  {}
                    :topology $ lagopus.alias/opt :triangle-list
                    :shader $ lagopus.alias/opt $ inline-shader |stitch-bg
                    :attrs-list $ lagopus.alias/opt $ [] (lagopus.alias/AttrShorthand :float32x3 :base) (lagopus.alias/AttrShorthand :float32x3 :position)
                    :data $ lagopus.alias/opt $ map-indexed chars
                      fn (idx c)
                        ->
                          [] (v3 0 0 0) (v3 1 0 0) (v3 1 -1 0) (v3 0 0 0) (v3 1 -1 0) (v3 0 -1 0)
                          map $ fn (x)
                            {} (:base position)
                              :position $ &v+ (v-scale x size)
                                v-scale
                                  v3 (+ size gap) 0 0
                                  , idx
                  select-keys props $ [] :hit-region
                object $ {}
                  :topology $ lagopus.alias/opt :triangle-list
                  :shader $ lagopus.alias/opt $ inline-shader |stitch-line
                  :attrs-list $ lagopus.alias/opt $ [] (lagopus.alias/AttrShorthand :float32x3 :base) (lagopus.alias/AttrShorthand :float32x3 :position) (lagopus.alias/AttrShorthand :uint32 :value)
                  :data $ lagopus.alias/opt $ map-indexed chars
                    fn (idx c)
                      let
                          pattern $ stitch-pattern c
                        map stitch-strokes $ fn (info)
                          let
                              x $ lagopus.math/require-v3 $ .unwrap (get info :position)
                              data-idx $ decode-map-as
                                .unwrap $ get info :data
                                , 'Number
                            {}
                              :base $ stitch-val position
                              :position $ stitch-val $ &v+ (v-scale x s0)
                                v-scale
                                  v3 (+ size gap) 0 0
                                  , idx
                              :value $ stitch-val $ if
                                = |1 $ .unwrap $ get pattern data-idx
                                , 1 0
          :examples $ []
          :schema $ quote $ Fn (Map Tag lagopus.alias/OptionValue) (-> JsObject) (:features :io :state) (:open :decode)
        'stitch-strokes $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def stitch-strokes
            let
                shift 0.2
              -> (range 4)
                mapcat $ fn (i)
                  fn-type $ Fn Number $ ->
                    List $ Map Tag StitchField
                  -> (range 4)
                    mapcat $ fn (j)
                      fn-type $ Fn Number $ ->
                        List $ Map Tag StitchField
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
                          stroke-point
                            &v+ base $ v3 -0.2 0.2 0
                            , base-idx
                          stroke-point
                            &v+ base $ v3 0.2 0.2 0
                            , base-idx
                          stroke-point
                            &v+ base $ v3 -0.2 -0.2 0
                            , base-idx
                          stroke-point
                            &v+ base $ v3 0.2 0.2 0
                            , base-idx
                          stroke-point
                            &v+ base $ v3 -0.2 -0.2 0
                            , base-idx
                          stroke-point
                            &v+ base-bottom-right $ v3 0.2 0.2 0
                            , base-idx
                          stroke-point
                            &v+ base $ v3 -0.2 -0.2 0
                            , base-idx
                          stroke-point
                            &v+ base-bottom-right $ v3 0.2 0.2 0
                            , base-idx
                          stroke-point
                            &v+ base-bottom-right $ v3 -0.2 -0.2 0
                            , base-idx
                          stroke-point
                            &v+ base-bottom-right $ v3 0.2 0.2 0
                            , base-idx
                          stroke-point
                            &v+ base-bottom-right $ v3 -0.2 -0.2 0
                            , base-idx
                          stroke-point
                            &v+ base-bottom-right $ v3 0.2 -0.2 0
                            , base-idx
                          ; "|next stroke"
                          stroke-point
                            &v+ base-top-right $ v3 -0.2 0.2 0
                            , base-idx-next
                          stroke-point
                            &v+ base-top-right $ v3 0.2 -0.2 0
                            , base-idx-next
                          stroke-point
                            &v+ base-top-right $ v3 0.2 0.2 0
                            , base-idx-next
                          stroke-point
                            &v+ base-top-right $ v3 -0.2 0.2 0
                            , base-idx-next
                          stroke-point
                            &v+ base-top-right $ v3 0.2 -0.2 0
                            , base-idx-next
                          stroke-point
                            &v+ base-bottom-left $ v3 -0.2 0.2 0
                            , base-idx-next
                          stroke-point
                            &v+ base-top-right $ v3 0.2 -0.2 0
                            , base-idx-next
                          stroke-point
                            &v+ base-bottom-left $ v3 -0.2 -0.2 0
                            , base-idx-next
                          stroke-point
                            &v+ base-bottom-left $ v3 -0.2 0.2 0
                            , base-idx-next
                          stroke-point
                            &v+ base-bottom-left $ v3 0.2 -0.2 0
                            , base-idx-next
                          stroke-point
                            &v+ base-bottom-left $ v3 -0.2 0.2 0
                            , base-idx-next
                          stroke-point
                            &v+ base-bottom-left $ v3 -0.2 -0.2 0
                            , base-idx-next
          :examples $ []
          :schema $ quote $ List (Map Tag StitchField)
        'stitch-val $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn stitch-val (v) v
          :examples $ []
          :schema $ quote $ Fn StitchField (-> StitchField)
        'stroke-point $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn stroke-point (position data)
            {}
              :position $ stitch-val position
              :data $ stitch-val data
          :examples $ []
          :schema $ quote $ Fn quaternion.vector/V3 Number
            -> $ Map Tag StitchField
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
              quasiquote $ include-text ~shader
          :examples $ []
          :schema $ quote $ Macro (Expr String)
            -> $ Expr String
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
    'lagopus.core.events $ %{} 'FileEntry
      :defs $ {}
        'CanvasEventTarget $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait CanvasEventTarget
            :onclick $ Fn JsObject (-> Unit) (:features :js-ffi :state)
            :onpointerdown $ Fn JsObject (-> Unit) (:features :js-ffi :state)
            :onpointermove $ Fn JsObject (-> Unit) (:features :js-ffi :state)
            :onpointerup $ Fn JsObject (-> Unit) (:features :js-ffi :state)
            :onpointerleave $ Fn JsObject (-> Unit) (:features :js-ffi :state)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
            :writable $ #{} :onclick :onpointerdown :onpointerleave :onpointermove :onpointerup
          :schema $ quote Trait
        'HitRegionHost $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait HitRegionHost (:position JsObject) (:radius Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'HitTreeNode $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait HitTreeNode (:type String)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'PointerEventHost $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait PointerEventHost (:client-x Number) (:client-y Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'handle-screen-click! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn handle-screen-click! (event)
            let
                ev $ js-cast event PointerEventHost
                win $ js-cast js/window WindowHost
                win-w $ win :inner-width
                win-h $ win :inner-height
                x $ - (ev :client-x) (* win-w 0.5)
                y $ - 0 $ - (ev :client-y) (* win-h 0.5)
                scale-radio $ * 0.002 0.5 win-w
                scale @persp/*viewer-scale
                *best-r $ ref 1000000000
                *best-cb $ ref $ assert-type None (Option JsValue)
              traverse-hit-tree! (state/get-lagopus-tree) ([])
                fn (node _coord)
                  fn-type $ Fn JsValue (List Number) (-> Unit) (:features :js-ffi :state)
                  let
                      reg-val $ raw-prop node |hitRegion
                    if (js-nullish? reg-val) &unit $ let
                        reg $ js-cast reg-val HitRegionHost
                        cb-val $ raw-prop (js-value:from reg-val) |onHit
                      if (js-nullish? cb-val) &unit $ let
                          pos-list $ decode-map-as
                            calcit.js/to-calcit-data $ reg :position
                            List Number
                          mapped $ persp/transform-3d pos-list
                          sx $ * (persp/v-at mapped 0) scale-radio
                          sy $ * (persp/v-at mapped 1) scale-radio
                          r $ persp/v-at mapped 2
                          mr $ * scale-radio (reg :radius)
                            / (+ state/cone-back-scale 1) (+ r state/cone-back-scale)
                          dist $ persp/c-distance ([] sx sy) ([] x y)
                        if
                          and
                            <= dist $ * (+ 4 mr) scale
                            > r $ * -0.8 state/cone-back-scale
                            < r @*best-r
                          do (reset! *best-r r)
                            reset! *best-cb $ Some $ js-value:from cb-val
                            , &unit
                          , &unit
              match @*best-cb
                (:some cb-val)
                  let
                      cb! $ js-cast cb-val $ Fn JsObject JsValue (-> Unit) (:features :js-ffi)
                    cb! event $ state/get-proxied-dispatch
                (:none) &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject (-> Unit) (:features :js-ffi :state)
        'handle-screen-mousedown! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn handle-screen-mousedown! (event)
            let
                ev $ js-cast event PointerEventHost
                win $ js-cast js/window WindowHost
                win-w $ win :inner-width
                win-h $ win :inner-height
                x $ - (ev :client-x) (* win-w 0.5)
                y $ - 0 $ - (ev :client-y) (* win-h 0.5)
                scale-radio $ * 0.002 0.5 win-w
                scale @persp/*viewer-scale
                *best-r $ ref 1000000000
                *best-cb $ ref $ assert-type None (Option JsValue)
                *best-coord $ ref $ assert-type ([]) (List Number)
              traverse-hit-tree! (state/get-lagopus-tree) ([])
                fn (node coord)
                  fn-type $ Fn JsValue (List Number) (-> Unit) (:features :js-ffi :state)
                  let
                      reg-val $ raw-prop node |hitRegion
                    if (js-nullish? reg-val) &unit $ let
                        reg $ js-cast reg-val HitRegionHost
                        cb-val $ raw-prop (js-value:from reg-val) |onMousedown
                      if (js-nullish? cb-val) &unit $ let
                          pos-list $ decode-map-as
                            calcit.js/to-calcit-data $ reg :position
                            List Number
                          mapped $ persp/transform-3d pos-list
                          sx $ * (persp/v-at mapped 0) scale-radio
                          sy $ * (persp/v-at mapped 1) scale-radio
                          r $ persp/v-at mapped 2
                          mr $ * scale-radio (reg :radius)
                            / (+ state/cone-back-scale 1) (+ r state/cone-back-scale)
                          dist $ persp/c-distance ([] sx sy) ([] x y)
                        if
                          and
                            <= dist $ * (+ 4 mr) scale
                            > r $ * -0.8 state/cone-back-scale
                            < r @*best-r
                          do (reset! *best-r r)
                            reset! *best-cb $ Some $ js-value:from cb-val
                            reset! *best-coord coord
                            , &unit
                          , &unit
              match @*best-cb
                (:some cb-val)
                  let
                      cb! $ js-cast cb-val $ Fn JsObject JsValue (-> Unit) (:features :js-ffi)
                    cb! event $ state/get-proxied-dispatch
                    swap! state/*mouse-holding-paths $ fn (ps) (conj ps @*best-coord)
                    , &unit
                (:none) &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject (-> Unit) (:features :js-ffi :state)
        'handle-screen-mousemove! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn handle-screen-mousemove! (event)
            let
                paths @state/*mouse-holding-paths
              if
                > (count paths) 0
                do
                  each paths $ fn (p)
                    fn-type $ Fn (List Number) (-> Unit) (:features :js-ffi :state)
                    let
                        node-val $ load-tree-node (state/get-lagopus-tree) p
                      if (js-nullish? node-val) &unit $ let
                          reg-val $ raw-prop (js-value:from node-val) |hitRegion
                        if (js-nullish? reg-val) &unit $ let
                            cb-val $ raw-prop (js-value:from reg-val) |onMousemove
                          if (js-nullish? cb-val) &unit $ let
                              cb! $ js-cast cb-val $ Fn JsObject JsValue (-> Unit) (:features :js-ffi)
                            cb! event $ state/get-proxied-dispatch
                  , &unit
                , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject (-> Unit) (:features :js-ffi :state)
        'handle-screen-mouseup! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn handle-screen-mouseup! (event)
            let
                paths @state/*mouse-holding-paths
              if
                > (count paths) 0
                do
                  each paths $ fn (p)
                    fn-type $ Fn (List Number) (-> Unit) (:features :js-ffi :state)
                    let
                        node-val $ load-tree-node (state/get-lagopus-tree) p
                      if (js-nullish? node-val) &unit $ let
                          reg-val $ raw-prop (js-value:from node-val) |hitRegion
                        if (js-nullish? reg-val) &unit $ let
                            cb-val $ raw-prop (js-value:from reg-val) |onMouseup
                          if (js-nullish? cb-val) &unit $ let
                              cb! $ js-cast cb-val $ Fn JsObject JsValue (-> Unit) (:features :js-ffi)
                            cb! event $ state/get-proxied-dispatch
                  reset! state/*mouse-holding-paths $ []
                  , &unit
                , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject (-> Unit) (:features :js-ffi :state)
        'load-gamepad-control! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn load-gamepad-control! ()
            ; Gamepad camera control is driven focus-aware by canvas-ui + camera-rig
            , &unit
          :examples $ []
          :schema $ quote $ Fn (-> Unit)
        'load-tree-node $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn load-tree-node (tree path)
            if
              or (js-nullish? tree)
                = (count path) 0
              , tree $ let
                  node $ js-cast tree HitTreeNode
                  children-val $ raw-prop tree |children
                if
                  or
                    not= (node :type) |group
                    js-nullish? children-val
                  js-value:from js/null
                  let
                      idx $ .unwrap-or (nth path 0) 0
                    load-tree-node
                      js-value:from $ calcit.js/aget children-val idx
                      rest path
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (List Number) (-> JsValue) (:features :js-ffi)
        'register-shader-result! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn register-shader-result! (handler)
            calcit.js/js-set js/globalThis |__lagopusHandleCompilationInfo $ js-value:from handler
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (-> Unit) (:features :js-ffi)
        'setup-mouse-events! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn setup-mouse-events! (canvas)
            let
                el $ js-cast canvas CanvasEventTarget
              calcit.js/js-set el :onclick handle-screen-click!
              calcit.js/js-set el :onpointerdown handle-screen-mousedown!
              calcit.js/js-set el :onpointermove handle-screen-mousemove!
              calcit.js/js-set el :onpointerup handle-screen-mouseup!
              calcit.js/js-set el :onpointerleave handle-screen-mouseup!
              , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject (-> Unit) (:features :js-ffi :state)
        'setup-remote-control! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn setup-remote-control! ()
            raise "|Remote control has been removed in pure Calcit Lagopus core; use Gamepad or mouse controls instead."
          :examples $ []
          :schema $ quote $ Fn (-> Unit)
        'traverse-hit-tree! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn traverse-hit-tree! (tree coord cb)
            if (js-nullish? tree) &unit $ let
                node $ js-cast tree HitTreeNode
              if
                = (node :type) |object
                cb tree coord
                if
                  = (node :type) |group
                  let
                      children-val $ raw-prop tree |children
                    if (js-nullish? children-val) &unit $ let
                        n $ raw-arr-len $ js-value:from children-val
                      loop
                          idx 0
                        if (< idx n)
                          do
                            traverse-hit-tree!
                              js-value:from $ calcit.js/aget children-val idx
                              conj coord idx
                              , cb
                            recur $ inc idx
                          , &unit
                  , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (List Number)
            Fn JsValue (List Number) (-> Unit) (:features :js-ffi :state)
            -> Unit
            :features :js-ffi :state
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.core.events
          :require (lagopus.core.state :as state) (lagopus.core.perspective :as persp) (lagopus.core.gpu :as core-gpu) (js-ffi.contract :as contract) (js-ffi.shared :as js-shared)
            webgpu-ffi.types :refer $ WindowHost
            lagopus.core.gpu :refer $ raw-arr-len raw-prop
    'lagopus.core.gpu $ %{} 'FileEntry
      :defs $ {}
        'AttrHost $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait AttrHost (:format String)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'ComputeOptsHost $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait ComputeOptsHost (:initial-buffer JsObject) (:particle-count Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'ComputeStateHost $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait ComputeStateHost (:pipeline 'webgpu-ffi.types/GpuComputePipeline) (:c-bg0 'webgpu-ffi.types/GpuBindGroup) (:c-bg1 'webgpu-ffi.types/GpuBindGroup) (:r-bg0 'webgpu-ffi.types/GpuBindGroup) (:r-bg1 'webgpu-ffi.types/GpuBindGroup) (:count Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'CopyableTypedArrayHost $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait CopyableTypedArrayHost (:byte-length Number) (:length Number)
            .set $ Fn CopyableTypedArrayHost JsObject $ -> Unit
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'PainterInfoHost $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait PainterInfoHost (:label String) (:topology String) (:shader-module JsObject) (:vertex-buffers-descriptors JsObject) (:vertex-buffers JsObject) (:vertices-length Number) (:indices JsValue) (:indices-count Number) (:get-params JsValue) (:textures JsValue) (:compute-options JsValue)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'RendererOptionsHost $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait RendererOptionsHost (:vertices JsObject) (:attrs-list JsObject) (:shader String) (:topology String) (:vertices-length Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'TextureSourceHost $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait TextureSourceHost (:w Number) (:h Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'TreeNodeHost $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait TreeNodeHost (:type String)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'call-tree-renderers! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn call-tree-renderers! (loop-times command-encoder el)
            if (js-nullish? el) &unit $ let
                node $ js-cast el TreeNodeHost
              if
                = (node :type) |object
                let
                    render-val $ raw-prop el |renderer
                  if (js-nullish? render-val) &unit $ let
                      render! $ js-cast render-val $ Fn Number GpuCommandEncoder (-> Unit) (:features :js-ffi)
                    render! loop-times command-encoder
                let
                    children-val $ raw-prop el |children
                  if (js-nullish? children-val) &unit $ let
                      n $ raw-arr-len $ js-value:from children-val
                    loop
                        idx 0
                      if (< idx n)
                        do
                          call-tree-renderers! loop-times command-encoder $ js-value:from $ calcit.js/aget children-val idx
                          recur $ inc idx
                        , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Number GpuCommandEncoder JsValue (-> Unit) (:features :js-ffi :state)
        'clear-canvas! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn clear-canvas! (command-encoder)
            let
                ctx $ js-cast (state/get-context) GpuCanvasContext
                tex $ ctx .get-current-texture
                view $ tex .create-view
                clear-val $ state/get-clear-color
                clear-color $ if (js-nullish? clear-val)
                  js-value:from $ js-object (:r 0) (:g 0) (:b 0) (:a 1)
                  , clear-val
                pass $ command-encoder .begin-render-pass $ js-object
                  :colorAttachments $ calcit.js/js-array $ js-object (:view view) (:clearValue clear-color) (:loadOp |clear) (:storeOp |store)
              pass .end
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn GpuCommandEncoder (-> Unit) (:features :js-ffi :state)
        'create-gpu-buffer $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn create-gpu-buffer (arr usage label is-u32?)
            let
                dev $ js-cast (state/get-device) GpuDevice
                ta $ js-cast arr CopyableTypedArrayHost
                byte-size $ align-byte-size $ ta :byte-length
                buf $ dev .create-buffer $ js-object (:label label) (:size byte-size) (:usage usage) (:mappedAtCreation true)
                mapped $ buf .get-mapped-range
                dst $ js-cast
                  if is-u32? (calcit.js/new js/Uint32Array mapped) (calcit.js/new js/Float32Array mapped)
                  , CopyableTypedArrayHost
              dst .set arr
              buf .unmap
              , buf
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject Number String Bool (-> GpuBuffer) (:features :js-ffi :state)
        'create-renderer $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn create-renderer (options)
            let
                opts $ js-cast options RendererOptionsHost
                dev $ js-cast (state/get-device) GpuDevice
                verts-arr $ opts :vertices
                v-count $ raw-arr-len $ js-value:from verts-arr
                v-bufs $ calcit.js/js-array
                attrs-arr $ opts :attrs-list
                a-count $ raw-arr-len $ js-value:from attrs-arr
                v-descs $ calcit.js/js-array
                opts-val $ js-value:from options
                indices-val $ raw-prop opts-val |indices
                indices-buf $ if (js-nullish? indices-val) (js-value:from js/null)
                  js-value:from $ create-gpu-buffer (contract/expect-object |indices indices-val) 16 |index true
                indices-count $ if (js-nullish? indices-val) 0 $ let
                    ita $ js-cast indices-val CopyableTypedArrayHost
                  ita :length
                shader-code $ opts :shader
                raw-label $ raw-prop opts-val |label
                label-str $ if (js-nullish? raw-label) |lagopus-object $ contract/expect-string |label raw-label
                shader-mod $ dev .create-shader-module $ js-object (:label label-str) (:code shader-code)
                comp-info $ js-cast (shader-mod .get-compilation-info) PromiseHost
              loop
                  i 0
                if (< i v-count)
                  let
                      v-arr $ contract/expect-object |vertex-buf $ calcit.js/aget verts-arr i
                      attr-host $ js-cast
                        contract/expect-object |attr $ calcit.js/aget attrs-arr i
                        , AttrHost
                      is-u32? $ = (attr-host :format) |uint32
                    raw-arr-push! v-bufs $ js-value:from $ create-gpu-buffer v-arr 40 |vertex is-u32?
                    recur $ inc i
                  , &unit
              loop
                  i 0
                if (< i a-count)
                  let
                      attr-host $ js-cast
                        contract/expect-object |attr $ calcit.js/aget attrs-arr i
                        , AttrHost
                      fmt $ attr-host :format
                      _ $ cond
                          or (= fmt |float32) (= fmt |float32x2) (= fmt |float32x3) (= fmt |float32x4) (= fmt |uint32)
                          , &unit
                        true $ raise $ str "|unsupported format " fmt
                      stride $ read-format-size fmt
                    raw-arr-push! v-descs $ js-value:from $ js-object
                      :attributes $ calcit.js/js-array $ js-object (:shaderLocation i) (:offset 0) (:format fmt)
                      :arrayStride stride
                      :stepMode |vertex
                    recur $ inc i
                  , &unit
              comp-info .then $ fn (info)
                fn-type $ Fn JsValue (-> Unit) (:features :js-ffi)
                let
                    handler-val $ raw-prop (js-value:from js/globalThis) |__lagopusHandleCompilationInfo
                  if (js-nullish? handler-val) &unit $ let
                      h! $ js-cast handler-val $ Fn JsValue String (-> Unit) (:features :js-ffi)
                    h! info shader-code
              js-object (:type |object)
                :hitRegion $ raw-prop opts-val |hitRegion
                :renderer $ make-painter $ js-object
                  :topology $ opts :topology
                  :shaderModule shader-mod
                  :vertexBuffersDescriptors v-descs
                  :vertexBuffers v-bufs
                  :verticesLength $ opts :vertices-length
                  :indices indices-buf
                  :indicesCount indices-count
                  :getParams $ raw-prop opts-val |getParams
                  :textures $ raw-prop opts-val |textures
                  :label label-str
                  :computeOptions $ raw-prop opts-val |computeOptions
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject (-> JsObject) (:features :js-ffi :state)
        'create-texture-from-source $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn create-texture-from-source (device source)
            let
                dev $ js-cast device GpuDevice
                src $ js-cast source TextureSourceHost
                w $ src :w
                h $ src :h
                tex $ dev .create-texture $ js-object
                  :size $ js-object (:width w) (:height h)
                  :format |rgba8unorm
                  :usage 22
                q $ .-queue dev
              q .copy-external-image-to-texture source
                js-object $ :texture tex
                js-object (:width w) (:height h)
              , tex
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject JsObject (-> GpuTexture) (:features :js-ffi)
        'enable-bloom! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn enable-bloom! () (state/set-bloom-enabled! true)
          :examples $ []
          :schema $ quote $ Fn (-> Unit) (:features :state)
        'initialize-canvas-textures! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn initialize-canvas-textures! ()
            let
                dev $ js-cast (state/get-device) GpuDevice
                win $ js-cast js/window WindowHost
                dpr $ .unwrap-or
                  js-nullish->option $ win :device-pixel-ratio
                  , 1
                w $ floor $ * (win :inner-width) dpr
                h $ floor $ * (win :inner-height) dpr
                depth-tex $ dev .create-texture $ js-object
                  :size $ calcit.js/js-array w h
                  :dimension |2d
                  :format |depth24plus-stencil8
                  :usage 17
                canvas-tex $ dev .create-texture $ js-object
                  :size $ calcit.js/js-array w h
                  :format |bgra8unorm
                  :usage 21
              state/set-depth-texture! $ js-value:from depth-tex
              state/set-canvas-texture! $ js-value:from canvas-tex
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi :state)
        'initialize-context! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn initialize-context! ()
            let
                nav $ js-cast js/navigator NavigatorHost
              match
                js-nullish->option $ nav :gpu
                (:none)
                  do
                    js-shared/console-error! "|WebGPU cannot be initialized - navigator.gpu not found"
                    js-value:from js/null
                (:some gpu)
                  let
                      adapter-val $ calcit.js/js-await $ gpu .request-adapter
                    match (js-nullish->option adapter-val)
                      (:none)
                        do
                          js-shared/console-error! "|WebGPU cannot be initialized - Adapter not found"
                          js-value:from js/null
                      (:some adapter)
                        let
                            device $ calcit.js/js-await $ adapter .request-device
                            lost-p $ js-cast (device :lost) PromiseHost
                          lost-p .then $ fn (_info)
                            fn-type $ Fn JsValue (-> Unit) (:features :js-ffi)
                            js-shared/console-error! "|WebGPU device lost"
                          state/set-device! $ js-value:from device
                          let
                              doc $ js-cast js/document DocumentHost
                              canvas-val $ doc .get-element-by-id |canvas-container
                            match (js-nullish->option canvas-val)
                              (:none)
                                do (js-shared/console-error! "|Canvas #canvas-container not found") (js-value:from js/null)
                              (:some canvas-obj)
                                let
                                    canvas $ js-cast canvas-obj CanvasElement
                                    ctx-val $ canvas .get-context |webgpu
                                  match (js-nullish->option ctx-val)
                                    (:none)
                                      do (js-shared/console-error! "|Canvas does not support WebGPU") (js-value:from js/null)
                                    (:some ctx-obj)
                                      let
                                          ctx $ js-cast ctx-obj GpuCanvasContext
                                          win $ js-cast js/window WindowHost
                                          dpr $ .unwrap-or
                                            js-nullish->option $ win :device-pixel-ratio
                                            , 1
                                          w $ floor $ * (win :inner-width) dpr
                                          h $ floor $ * (win :inner-height) dpr
                                          fmt $ gpu .get-preferred-canvas-format
                                        calcit.js/js-set canvas :width w
                                        calcit.js/js-set canvas :height h
                                        ctx .configure $ js-object (:device device) (:format fmt) (:usage 17) (:alphaMode |premultiplied)
                                        state/set-context! $ js-value:from ctx-obj
                                        js-value:from $ js-object $ :device device
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsValue) (:features :js-ffi :state) (:async)
        'make-aligned-params-f32 $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn make-aligned-params-f32 (params-val)
            if (js-nullish? params-val) (calcit.js/new js/Float32Array 4)
              let
                  len $ raw-arr-len params-val
                  rem4 $ - len $ *
                    floor $ / len 4
                    , 4
                  padded $ if (= rem4 0)
                    if (< len 4) 4 len
                    + len $ - 4 rem4
                  out $ calcit.js/new js/Float32Array padded
                loop
                    i 0
                  if (< i len)
                    do
                      calcit.js/aset out i $ .unwrap-or
                        js-value:as-number $ js-value:from $ calcit.js/aget params-val i
                        , 0
                      recur $ inc i
                    , out
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (-> JsObject) (:features :js-ffi)
        'make-painter $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn make-painter (info)
            let
                pinfo $ js-cast info PainterInfoHost
                dev $ js-cast (state/get-device) GpuDevice
                ctx $ js-cast (state/get-context) GpuCanvasContext
                nav $ js-cast js/navigator NavigatorHost
                gpu $ .unwrap $ js-nullish->option (nav :gpu)
                fmt $ gpu .get-preferred-canvas-format
                label-str $ pinfo :label
                topology $ pinfo :topology
                strip-fmt $ if
                  or (= topology |line-strip) (= topology |triangle-strip)
                  js-value:from |uint32
                  js-value:from js/undefined
                shader-mod $ pinfo :shader-module
                v-descs $ pinfo :vertex-buffers-descriptors
                v-bufs $ pinfo :vertex-buffers
                v-len $ pinfo :vertices-length
                indices-val $ pinfo :indices
                indices-count $ pinfo :indices-count
                get-params-val $ pinfo :get-params
                textures-val $ pinfo :textures
                has-textures? $ if (js-nullish? textures-val) false $ >
                  raw-arr-len $ js-value:from textures-val
                  , 0
                compute-val $ pinfo :compute-options
                has-compute? $ not $ js-nullish? compute-val
                uniform-layout $ dev .create-bind-group-layout $ js-object
                  :label $ str label-str |@render-uniform
                  :entries $ calcit.js/js-array
                    js-object (:binding 0) (:visibility 3)
                      :buffer $ js-object $ :type |uniform
                    js-object (:binding 1) (:visibility 3)
                      :buffer $ js-object $ :type |uniform
                tex-layout $ if has-textures?
                  let
                      t-n $ raw-arr-len $ js-value:from textures-val
                      entries $ calcit.js/js-array $ js-object (:binding 0) (:visibility 2)
                        :sampler $ js-object
                    loop
                        i 0
                      if (< i t-n)
                        do
                          raw-arr-push! entries $ js-value:from $ js-object
                            :binding $ + i 1
                            :visibility 2
                            :texture $ js-object
                          recur $ inc i
                        , &unit
                    js-value:from $ dev .create-bind-group-layout $ js-object
                      :label $ str label-str |@tex-layout
                      :entries entries
                  js-value:from js/null
                tex-bg $ if has-textures?
                  let
                      t-n $ raw-arr-len $ js-value:from textures-val
                      sampler $ dev .create-sampler $ js-object (:magFilter |linear) (:minFilter |linear)
                      entries $ calcit.js/js-array $ js-object (:binding 0) (:resource sampler)
                    loop
                        i 0
                      if (< i t-n)
                        let
                            tex-host $ js-cast
                              contract/expect-object |tex $ calcit.js/aget textures-val i
                              , GpuTexture
                          raw-arr-push! entries $ js-value:from $ js-object
                            :binding $ + i 1
                            :resource $ tex-host .create-view
                          recur $ inc i
                        , &unit
                    js-value:from $ dev .create-bind-group $ js-object
                      :label $ str label-str |@tex-bg
                      :layout tex-layout
                      :entries entries
                  js-value:from js/null
                compute-p-layout $ dev .create-bind-group-layout $ js-object
                  :label $ str label-str |@compute-p
                  :entries $ calcit.js/js-array
                    js-object (:binding 0) (:visibility 4)
                      :buffer $ js-object $ :type |read-only-storage
                    js-object (:binding 1) (:visibility 4)
                      :buffer $ js-object $ :type |storage
                render-p-layout $ dev .create-bind-group-layout $ js-object
                  :label $ str label-str |@render-p
                  :entries $ calcit.js/js-array
                    js-object (:binding 0) (:visibility 3)
                      :buffer $ js-object $ :type |read-only-storage
                    js-object (:binding 1) (:visibility 3)
                      :buffer $ js-object $ :type |read-only-storage
                compute-u-layout $ dev .create-bind-group-layout $ js-object
                  :label $ str label-str |@compute-u
                  :entries $ calcit.js/js-array
                    js-object (:binding 0) (:visibility 4)
                      :buffer $ js-object $ :type |uniform
                    js-object (:binding 1) (:visibility 4)
                      :buffer $ js-object $ :type |uniform
                compute-state $ if has-compute?
                  let
                      c-obj $ js-cast compute-val ComputeOptsHost
                      init-buf $ c-obj :initial-buffer
                      init-ta $ js-cast init-buf CopyableTypedArrayHost
                      byte-len $ init-ta :byte-length
                      p-count $ c-obj :particle-count
                      buf0 $ create-gpu-buffer init-buf 160 (str label-str |@p0) false
                      buf1 $ create-gpu-buffer init-buf 160 (str label-str |@p1) false
                      c-bg0 $ dev .create-bind-group $ js-object (:layout compute-p-layout)
                        :entries $ calcit.js/js-array
                          js-object (:binding 0)
                            :resource $ js-object (:buffer buf0) (:size byte-len)
                          js-object (:binding 1)
                            :resource $ js-object (:buffer buf1) (:size byte-len)
                      c-bg1 $ dev .create-bind-group $ js-object (:layout compute-p-layout)
                        :entries $ calcit.js/js-array
                          js-object (:binding 0)
                            :resource $ js-object (:buffer buf1) (:size byte-len)
                          js-object (:binding 1)
                            :resource $ js-object (:buffer buf0) (:size byte-len)
                      r-bg0 $ dev .create-bind-group $ js-object (:layout render-p-layout)
                        :entries $ calcit.js/js-array
                          js-object (:binding 0)
                            :resource $ js-object (:buffer buf0) (:size byte-len)
                          js-object (:binding 1)
                            :resource $ js-object (:buffer buf1) (:size byte-len)
                      r-bg1 $ dev .create-bind-group $ js-object (:layout render-p-layout)
                        :entries $ calcit.js/js-array
                          js-object (:binding 0)
                            :resource $ js-object (:buffer buf1) (:size byte-len)
                          js-object (:binding 1)
                            :resource $ js-object (:buffer buf0) (:size byte-len)
                      c-pipe $ dev .create-compute-pipeline $ js-object
                        :label $ str label-str |@compute
                        :layout $ dev .create-pipeline-layout $ js-object
                          :bindGroupLayouts $ calcit.js/js-array compute-u-layout compute-p-layout
                        :compute $ js-object (:module shader-mod) (:entryPoint |main)
                    js-value:from $ js-object (:pipeline c-pipe) (:cBg0 c-bg0) (:cBg1 c-bg1) (:rBg0 r-bg0) (:rBg1 r-bg1) (:count p-count)
                  js-value:from js/null
                pipe-layouts $ calcit.js/js-array uniform-layout
                blend-state $ js-object
                  :color $ js-object (:srcFactor |src-alpha) (:dstFactor |one-minus-src-alpha) (:operation |add)
                  :alpha $ js-object (:srcFactor |one) (:dstFactor |one-minus-src-alpha) (:operation |add)
                uniform-f32 $ ta/alloc-float32 20
                uniform-buf $ dev .create-buffer $ js-object
                  :label $ str label-str |@u
                  :size 80
                  :usage 72
              if has-textures? (raw-arr-push! pipe-layouts tex-layout) &unit
              if has-compute?
                raw-arr-push! pipe-layouts $ js-value:from render-p-layout
                , &unit
              let
                  render-pipe $ dev .create-render-pipeline $ js-object
                    :label $ str label-str |@render
                    :layout $ dev .create-pipeline-layout $ js-object (:bindGroupLayouts pipe-layouts)
                    :vertex $ js-object (:module shader-mod) (:entryPoint |vertex_main) (:buffers v-descs)
                    :fragment $ js-object (:module shader-mod) (:entryPoint |fragment_main)
                      :targets $ calcit.js/js-array $ js-object (:format fmt) (:blend blend-state)
                    :primitive $ js-object (:topology topology) (:stripIndexFormat strip-fmt)
                    :depthStencil $ js-object (:depthWriteEnabled true) (:depthCompare |less) (:format |depth24plus-stencil8)
                  queue $ .-queue dev
                fn (loop-times command-encoder)
                  fn-type $ Fn Number GpuCommandEncoder (-> Unit) (:features :js-ffi :state)
                  let
                      look-at $ persp/new-lookat-point
                      look-dist $ persp/v-length look-at
                      fwd $ persp/v-normalize look-at
                      up @persp/*viewer-upward
                      right $ persp/v-cross fwd up
                      win $ js-cast js/window WindowHost
                      win-w $ win :inner-width
                      win-h $ win :inner-height
                      vp-ratio $ / win-h $ if (< win-w 1) 1 win-w
                      v-scale @persp/*viewer-scale
                      v-pos @persp/*viewer-position
                    calcit.js/aset uniform-f32 0 state/cone-back-scale
                    calcit.js/aset uniform-f32 1 vp-ratio
                    calcit.js/aset uniform-f32 2 look-dist
                    calcit.js/aset uniform-f32 3 v-scale
                    calcit.js/aset uniform-f32 4 $ persp/v-at fwd 0
                    calcit.js/aset uniform-f32 5 $ persp/v-at fwd 1
                    calcit.js/aset uniform-f32 6 $ persp/v-at fwd 2
                    calcit.js/aset uniform-f32 7 0
                    calcit.js/aset uniform-f32 8 $ persp/v-at up 0
                    calcit.js/aset uniform-f32 9 $ persp/v-at up 1
                    calcit.js/aset uniform-f32 10 $ persp/v-at up 2
                    calcit.js/aset uniform-f32 11 0
                    calcit.js/aset uniform-f32 12 $ persp/v-at right 0
                    calcit.js/aset uniform-f32 13 $ persp/v-at right 1
                    calcit.js/aset uniform-f32 14 $ persp/v-at right 2
                    calcit.js/aset uniform-f32 15 0
                    calcit.js/aset uniform-f32 16 $ persp/v-at v-pos 0
                    calcit.js/aset uniform-f32 17 $ persp/v-at v-pos 1
                    calcit.js/aset uniform-f32 18 $ persp/v-at v-pos 2
                    calcit.js/aset uniform-f32 19 0
                    queue .write-buffer uniform-buf 0 uniform-f32
                    let
                        raw-params $ if (js-nullish? get-params-val) (js-value:from js/null)
                          let
                              gp! $ js-cast get-params-val $ Fn (-> JsValue) (:features :js-ffi)
                            gp!
                        params-f32 $ make-aligned-params-f32 raw-params
                        params-buf $ create-gpu-buffer params-f32 72 |params false
                        u-entries $ calcit.js/js-array
                          js-object (:binding 0)
                            :resource $ js-object $ :buffer uniform-buf
                          js-object (:binding 1)
                            :resource $ js-object $ :buffer params-buf
                        ping $ - loop-times $ *
                          floor $ / loop-times 2
                          , 2
                      if has-compute?
                        let
                            cs $ js-cast compute-state ComputeStateHost
                            c-pass $ command-encoder .begin-compute-pass
                            c-bg $ if (= ping 0) (cs :c-bg0) (cs :c-bg1)
                            c-u-bg $ dev .create-bind-group $ js-object (:layout compute-u-layout) (:entries u-entries)
                            p-cnt $ cs :count
                          c-pass .set-pipeline $ cs :pipeline
                          c-pass .set-bind-group 0 c-u-bg
                          c-pass .set-bind-group 1 c-bg
                          c-pass .dispatch-workgroups $ ceil $ / p-cnt 64
                          c-pass .end
                        , &unit
                      let
                          need-clear? $ state/get-buffer-need-clear
                          load-op $ if need-clear? |clear |load
                          cc-val $ state/get-clear-color
                          clear-val $ if (js-nullish? cc-val)
                            js-value:from $ js-object (:r 0) (:g 0) (:b 0) (:a 1)
                            , cc-val
                          depth-tex $ js-cast (state/get-depth-texture) GpuTexture
                          swap-tex $ ctx .get-current-texture
                          view $ swap-tex .create-view
                          r-u-bg $ dev .create-bind-group $ js-object (:layout uniform-layout) (:entries u-entries)
                        state/set-buffer-need-clear! false
                        let
                            r-pass $ command-encoder .begin-render-pass $ js-object
                              :label $ str label-str |@render
                              :colorAttachments $ calcit.js/js-array $ js-object (:clearValue clear-val) (:loadOp load-op) (:storeOp |store) (:view view)
                              :depthStencilAttachment $ js-object
                                :view $ depth-tex .create-view
                                :depthClearValue 1
                                :depthLoadOp load-op
                                :depthStoreOp |store
                                :stencilLoadOp |clear
                                :stencilStoreOp |store
                          r-pass .set-pipeline render-pipe
                          r-pass .set-bind-group 0 r-u-bg
                          if has-textures?
                            r-pass .set-bind-group 1 $ js-cast tex-bg GpuBindGroup
                            , &unit
                          if has-compute?
                            let
                                cs $ js-cast compute-state ComputeStateHost
                                r-bg $ if (= ping 0) (cs :r-bg0) (cs :r-bg1)
                              r-pass .set-bind-group 1 r-bg
                            , &unit
                          let
                              vb-n $ raw-arr-len $ js-value:from v-bufs
                            loop
                                vi 0
                              if (< vi vb-n)
                                do
                                  r-pass .set-vertex-buffer vi $ js-cast (calcit.js/aget v-bufs vi) GpuBuffer
                                  recur $ inc vi
                                , &unit
                          if
                            not $ js-nullish? indices-val
                            do
                              r-pass .set-index-buffer (js-cast indices-val GpuBuffer) |uint32
                              r-pass .draw-indexed indices-count
                            r-pass .draw v-len
                          r-pass .end
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject
            -> $ Fn Number GpuCommandEncoder (-> Unit) (:features :js-ffi :state)
            :features :js-ffi :state
        'new-buffer-format-array $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn new-buffer-format-array (fmt data)
            contract/expect-object |typed-array $ cond
                = fmt |uint32
                js/Uint32Array.from data
              (or (= fmt |float32) (= fmt |float32x2) (= fmt |float32x3) (= fmt |float32x4))
                js/Float32Array.from data
              true $ raise $ str "|unsupported format " fmt
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn String (JsNullish JsObject) (-> JsObject) (:features :js-ffi)
        'new-buffer-format-length $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn new-buffer-format-length (fmt size)
            cond
                = fmt |float32
                calcit.js/new js/Float32Array size
              (= fmt |float32x2)
                calcit.js/new js/Float32Array $ * size 2
              (= fmt |float32x3)
                calcit.js/new js/Float32Array $ * size 3
              (= fmt |float32x4)
                calcit.js/new js/Float32Array $ * size 4
              (= fmt |uint32) (calcit.js/new js/Uint32Array size)
              true $ raise $ str "|unsupported format " fmt
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn String Number (-> JsObject) (:features :js-ffi)
        'paint-lagopus-tree! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn paint-lagopus-tree! ()
            let
                dev-val $ state/get-device
              if (js-nullish? dev-val) &unit $ let
                  dev $ js-cast dev-val GpuDevice
                  enc $ dev .create-command-encoder $ js-object (:label "|lagopus shared")
                  cnt $ state/next-paint-counter!
                  queue $ .-queue dev
                state/set-buffer-need-clear! true
                call-tree-renderers! cnt enc $ state/get-lagopus-tree
                if (state/get-buffer-need-clear) (clear-canvas! enc) &unit
                queue .submit $ calcit.js/js-array $ enc .finish
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi :state)
        'raw-arr-len $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn raw-arr-len (arr)
            contract/expect-number |array.length $ raw-prop arr |length
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (-> Number) (:features :js-ffi)
        'raw-arr-push! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn raw-arr-push! (arr val)
            let
                n $ raw-arr-len $ js-value:from arr
              calcit.js/aset arr n val
              , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject JsValue (-> Unit) (:features :js-ffi)
        'raw-prop $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn raw-prop (obj key)
            js-value:from $ calcit.js/js-get obj key
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue String (-> JsValue) (:features :js-ffi)
        'render-lagopus-tree! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn render-lagopus-tree! (tree dispatch) (state/set-proxied-dispatch! dispatch)
            state/set-lagopus-tree! $ js-value:from tree
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject JsValue (-> Unit) (:features :js-ffi :state)
        'reset-canvas-size! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn reset-canvas-size! (canvas)
            let
                el $ js-cast canvas CanvasElement
                st $ .-style el
                win $ js-cast js/window WindowHost
                dpr $ .unwrap-or
                  js-nullish->option $ win :device-pixel-ratio
                  , 1
                win-w $ win :inner-width
                win-h $ win :inner-height
              calcit.js/js-set st :height $ str win-h |px
              calcit.js/js-set st :width $ str win-w |px
              calcit.js/js-set el :height $ floor $ * win-h dpr
              calcit.js/js-set el :width $ floor $ * win-w dpr
              , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject (-> Unit) (:features :js-ffi)
        'u32buffer $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn u32buffer (data)
            contract/expect-object |u32 $ js/Uint32Array.from data
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject (-> JsObject) (:features :js-ffi)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.core.gpu
          :require (lagopus.core.state :as state) (lagopus.core.perspective :as persp) (js-ffi.contract :as contract) (js-ffi.shared :as js-shared) (js-ffi.typed-arrays :as ta)
            webgpu-ffi.types :refer $ CanvasElement DocumentHost GpuBindGroup GpuBuffer GpuCanvasContext GpuCommandEncoder GpuDevice GpuTexture NavigatorHost PromiseHost WindowHost
            webgpu-ffi.constants :refer $ align-byte-size read-format-size
    'lagopus.core.perspective $ %{} 'FileEntry
      :defs $ {}
        '*viewer-forward $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *viewer-forward ([] 0 0 -1)
          :examples $ []
          :schema $ quote $ Ref (List Number)
        '*viewer-position $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *viewer-position ([] 0 0 600)
          :examples $ []
          :schema $ quote $ Ref (List Number)
        '*viewer-scale $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *viewer-scale 1
          :examples $ []
          :schema $ quote $ Ref Number
        '*viewer-upward $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *viewer-upward ([] 0 1 0)
          :examples $ []
          :schema $ quote $ Ref (List Number)
        'c-distance $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn c-distance (a b)
            let
                dx $ - (v-at a 0) (v-at b 0)
                dy $ - (v-at a 1) (v-at b 1)
              sqrt $ + (* dx dx) (* dy dy)
          :examples $ []
          :schema $ quote $ Fn (List Number) (List Number) (-> Number)
        'change-scale-by! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn change-scale-by! (v)
            let
                cur @*viewer-scale
                next $ + cur $ * cur v
              if (>= next 0.1)
                do (reset! *viewer-scale next) &unit
                , &unit
          :examples $ []
          :schema $ quote $ Fn Number (-> Unit) (:features :state)
        'get-viewer-forward-js $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-viewer-forward-js ()
            let
                v @*viewer-forward
              calcit.js/js-array (v-at v 0) (v-at v 1) (v-at v 2)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsObject) (:features :js-ffi :state)
        'get-viewer-position-js $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-viewer-position-js ()
            let
                v @*viewer-position
              calcit.js/js-array (v-at v 0) (v-at v 1) (v-at v 2)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsObject) (:features :js-ffi :state)
        'get-viewer-scale $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-viewer-scale () @*viewer-scale
          :examples $ []
          :schema $ quote $ Fn (-> Number) (:features :state)
        'get-viewer-upward-js $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-viewer-upward-js ()
            let
                v @*viewer-upward
              calcit.js/js-array (v-at v 0) (v-at v 1) (v-at v 2)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsObject) (:features :js-ffi :state)
        'move-viewer-by! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn move-viewer-by! (x0 y0 z0)
            let
                move-ratio $ / 1 @*viewer-scale
                dv $ to-viewer-axis x0 y0 z0
                pos @*viewer-position
              reset! *viewer-position $ v-add pos $ v-scale dv move-ratio
              , &unit
          :examples $ []
          :schema $ quote $ Fn Number Number Number (-> Unit) (:features :state)
        'new-lookat-point $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn new-lookat-point () (v-scale @*viewer-forward 600)
          :examples $ []
          :schema $ quote $ Fn
            -> $ List Number
            :features :state
        'new-lookat-point-js $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn new-lookat-point-js ()
            let
                v $ new-lookat-point
              calcit.js/js-array (v-at v 0) (v-at v 1) (v-at v 2)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsObject) (:features :js-ffi :state)
        'rotate-glance-by! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn rotate-glance-by! (x y)
            let
                move-ratio $ / 1 @*viewer-scale
              if (not= x 0)
                let
                    da $ * x 0.1 move-ratio
                    forward @*viewer-forward
                    upward @*viewer-upward
                    rightward $ v-cross upward forward
                  reset! *viewer-forward $ v-add
                    v-scale forward $ cos da
                    v-scale rightward $ sin da
                  , &unit
                , &unit
              if (not= y 0)
                let
                    da $ * y 0.1 move-ratio
                    forward @*viewer-forward
                    upward @*viewer-upward
                  reset! *viewer-forward $ v-add
                    v-scale forward $ cos da
                    v-scale upward $ sin da
                  reset! *viewer-upward $ v-add
                    v-scale upward $ cos da
                    v-scale forward $ - 0 $ sin da
                  , &unit
                , &unit
          :examples $ []
          :schema $ quote $ Fn Number Number (-> Unit) (:features :state)
        'set-viewer-forward-js! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-viewer-forward-js! (arr)
            reset! *viewer-forward $ decode-map-as (calcit.js/to-calcit-data arr) (List Number)
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject (-> Unit) (:features :js-ffi :state)
        'set-viewer-position-js! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-viewer-position-js! (arr)
            reset! *viewer-position $ decode-map-as (calcit.js/to-calcit-data arr) (List Number)
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject (-> Unit) (:features :js-ffi :state)
        'set-viewer-scale! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-viewer-scale! (v) (reset! *viewer-scale v) &unit
          :examples $ []
          :schema $ quote $ Fn Number (-> Unit) (:features :state)
        'set-viewer-upward-js! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-viewer-upward-js! (arr)
            reset! *viewer-upward $ decode-map-as (calcit.js/to-calcit-data arr) (List Number)
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject (-> Unit) (:features :js-ffi :state)
        'spin-glance-by! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn spin-glance-by! (v)
            if (not= v 0)
              let
                  move-ratio $ / 1 @*viewer-scale
                  da $ * v 0.1 move-ratio
                  forward @*viewer-forward
                  upward @*viewer-upward
                  rightward $ v-cross upward forward
                reset! *viewer-upward $ v-add
                  v-scale upward $ cos da
                  v-scale rightward $ sin da
                , &unit
              , &unit
          :examples $ []
          :schema $ quote $ Fn Number (-> Unit) (:features :state)
        'to-viewer-axis $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn to-viewer-axis (x y z)
            let
                forward @*viewer-forward
                upward @*viewer-upward
                rightward $ v-cross upward forward
              v-add
                v-add
                  v-scale rightward $ - 0 x
                  v-scale upward y
                v-scale forward $ - 0 z
          :examples $ []
          :schema $ quote $ Fn Number Number Number
            -> $ List Number
            :features :state
        'transform-3d $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn transform-3d (p0)
            let
                point $ v-sub p0 @*viewer-position
                look-distance $ new-lookat-point
                upward @*viewer-upward
                rightward $ v-cross upward @*viewer-forward
                s cone-back-scale
                r $ / (v-dot point look-distance) (v-square look-distance)
                screen-scale $ / (+ s 1) (+ r s)
                yp $ * (v-dot point upward) screen-scale
                xp $ *
                  - 0 $ v-dot point rightward
                  , screen-scale
                scale @*viewer-scale
              [] (* xp scale) (* yp scale) (* r scale)
          :examples $ []
          :schema $ quote $ Fn (List Number)
            -> $ List Number
            :features :state
        'v-add $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn v-add (a b)
            []
              + (v-at a 0) (v-at b 0)
              + (v-at a 1) (v-at b 1)
              + (v-at a 2) (v-at b 2)
          :examples $ []
          :schema $ quote $ Fn (List Number) (List Number)
            -> $ List Number
        'v-at $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn v-at (v idx)
            .unwrap-or (nth v idx) 0
          :examples $ []
          :schema $ quote $ Fn (List Number) Number (-> Number)
        'v-cross $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn v-cross (a b)
            let
                ax $ v-at a 0
                ay $ v-at a 1
                az $ v-at a 2
                bx $ v-at b 0
                by $ v-at b 1
                bz $ v-at b 2
              []
                - (* ay bz) (* az by)
                - (* az bx) (* ax bz)
                - (* ax by) (* ay bx)
          :examples $ []
          :schema $ quote $ Fn (List Number) (List Number)
            -> $ List Number
        'v-dot $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn v-dot (a b)
            +
              * (v-at a 0) (v-at b 0)
              * (v-at a 1) (v-at b 1)
              * (v-at a 2) (v-at b 2)
          :examples $ []
          :schema $ quote $ Fn (List Number) (List Number) (-> Number)
        'v-length $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn v-length (v)
            sqrt $ v-square v
          :examples $ []
          :schema $ quote $ Fn (List Number) (-> Number)
        'v-normalize $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn v-normalize (v)
            let
                len $ v-length v
              if (> len 0.000001)
                v-scale v $ / 1 len
                , v
          :examples $ []
          :schema $ quote $ Fn (List Number)
            -> $ List Number
        'v-scale $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn v-scale (v s)
            []
              * (v-at v 0) s
              * (v-at v 1) s
              * (v-at v 2) s
          :examples $ []
          :schema $ quote $ Fn (List Number) Number
            -> $ List Number
        'v-square $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn v-square (v)
            let
                x $ v-at v 0
                y $ v-at v 1
                z $ v-at v 2
              + (* x x) (* y y) (* z z)
          :examples $ []
          :schema $ quote $ Fn (List Number) (-> Number)
        'v-sub $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn v-sub (a b)
            []
              - (v-at a 0) (v-at b 0)
              - (v-at a 1) (v-at b 1)
              - (v-at a 2) (v-at b 2)
          :examples $ []
          :schema $ quote $ Fn (List Number) (List Number)
            -> $ List Number
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.core.perspective
          :require $ lagopus.core.state :refer $ cone-back-scale
    'lagopus.core.state $ %{} 'FileEntry
      :defs $ {}
        '*bloom-enabled $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *bloom-enabled false
          :examples $ []
          :schema $ quote $ Ref Bool
        '*buffer-need-clear $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *buffer-need-clear true
          :examples $ []
          :schema $ quote $ Ref Bool
        '*canvas-texture $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *canvas-texture None
          :examples $ []
          :schema $ quote $ Ref (Option JsValue)
        '*clear-color $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *clear-color None
          :examples $ []
          :schema $ quote $ Ref (Option JsValue)
        '*context $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *context None
          :examples $ []
          :schema $ quote $ Ref (Option JsValue)
        '*depth-texture $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *depth-texture None
          :examples $ []
          :schema $ quote $ Ref (Option JsValue)
        '*device $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *device None
          :examples $ []
          :schema $ quote $ Ref (Option JsValue)
        '*lagopus-tree $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *lagopus-tree None
          :examples $ []
          :schema $ quote $ Ref (Option JsValue)
        '*mouse-holding-paths $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *mouse-holding-paths ([])
          :examples $ []
          :schema $ quote $ Ref
            List $ List Number
        '*paint-counter $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *paint-counter 0
          :examples $ []
          :schema $ quote $ Ref Number
        '*proxied-dispatch $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *proxied-dispatch None
          :examples $ []
          :schema $ quote $ Ref (Option JsValue)
        'cone-back-scale $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def cone-back-scale 0.5
          :examples $ []
          :schema $ quote Number
        'get-bloom-enabled $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-bloom-enabled () @*bloom-enabled
          :examples $ []
          :schema $ quote $ Fn (-> Bool) (:features :state)
        'get-buffer-need-clear $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-buffer-need-clear () @*buffer-need-clear
          :examples $ []
          :schema $ quote $ Fn (-> Bool) (:features :state)
        'get-canvas-texture $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-canvas-texture () (unwrap-js-opt @*canvas-texture)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsValue) (:features :js-ffi :state)
        'get-clear-color $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-clear-color () (unwrap-js-opt @*clear-color)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsValue) (:features :js-ffi :state)
        'get-context $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-context () (unwrap-js-opt @*context)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsValue) (:features :js-ffi :state)
        'get-depth-texture $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-depth-texture () (unwrap-js-opt @*depth-texture)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsValue) (:features :js-ffi :state)
        'get-device $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-device () (unwrap-js-opt @*device)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsValue) (:features :js-ffi :state)
        'get-lagopus-tree $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-lagopus-tree () (unwrap-js-opt @*lagopus-tree)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsValue) (:features :js-ffi :state)
        'get-proxied-dispatch $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn get-proxied-dispatch () (unwrap-js-opt @*proxied-dispatch)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> JsValue) (:features :js-ffi :state)
        'next-paint-counter! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn next-paint-counter! ()
            let
                c @*paint-counter
              swap! *paint-counter inc
              , c
          :examples $ []
          :schema $ quote $ Fn (-> Number) (:features :state)
        'set-bloom-enabled! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-bloom-enabled! (v) (reset! *bloom-enabled v) &unit
          :examples $ []
          :schema $ quote $ Fn Bool (-> Unit) (:features :state)
        'set-buffer-need-clear! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-buffer-need-clear! (v) (reset! *buffer-need-clear v) &unit
          :examples $ []
          :schema $ quote $ Fn Bool (-> Unit) (:features :state)
        'set-canvas-texture! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-canvas-texture! (v)
            reset! *canvas-texture $ wrap-js-opt v
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (-> Unit) (:features :js-ffi :state)
        'set-clear-color! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-clear-color! (v)
            reset! *clear-color $ wrap-js-opt v
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (-> Unit) (:features :js-ffi :state)
        'set-context! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-context! (v)
            reset! *context $ wrap-js-opt v
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (-> Unit) (:features :js-ffi :state)
        'set-depth-texture! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-depth-texture! (v)
            reset! *depth-texture $ wrap-js-opt v
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (-> Unit) (:features :js-ffi :state)
        'set-device! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-device! (v)
            reset! *device $ wrap-js-opt v
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (-> Unit) (:features :js-ffi :state)
        'set-lagopus-tree! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-lagopus-tree! (v)
            reset! *lagopus-tree $ wrap-js-opt v
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (-> Unit) (:features :js-ffi :state)
        'set-proxied-dispatch! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn set-proxied-dispatch! (v)
            reset! *proxied-dispatch $ wrap-js-opt v
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue (-> Unit) (:features :js-ffi :state)
        'threshold $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def threshold 0.016
          :examples $ []
          :schema $ quote Number
        'unwrap-js-opt $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn unwrap-js-opt (opt)
            match opt
              (:some v) v
              (:none) (js-value:from js/null)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (Option JsValue) (-> JsValue) (:features :js-ffi)
        'wrap-js-opt $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn wrap-js-opt (v)
            if (js-nullish? v) None $ Some v
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsValue
            -> $ Option JsValue
            :features :js-ffi
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.core.state
          :require $ calcit.js :as js
    'lagopus.core.widgets $ %{} 'FileEntry
      :defs $ {}
        '*drag-cache $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *drag-cache ([] 0 0)
          :examples $ []
          :schema $ quote $ Ref (List Number)
        'PointerXY $ %{} 'CodeEntry (:doc |)
          :code $ quote $ deftrait PointerXY (:client-x Number) (:client-y Number)
          :examples $ []
          :ffi $ {} (:backend :js) (:kind :external-object) (:target :browser)
          :schema $ quote Trait
        'build-octa-renderer $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn build-octa-renderer (label pos-list size color-list hit-region)
            let
                geo $ [] ([] 1 0 0) ([] -1 0 0) ([] 0 1 0) ([] 0 -1 0) ([] 0 0 1) ([] 0 0 -1)
                indices $ [] 0 5 2 1 4 2 1 5 3 0 4 3
                pos-buf $ calcit.js/new js/Float32Array 48
                col-buf $ calcit.js/new js/Float32Array 48
                px $ persp/v-at pos-list 0
                py $ persp/v-at pos-list 1
                pz $ persp/v-at pos-list 2
                cr $ persp/v-at color-list 0
                cg $ persp/v-at color-list 1
                cb $ persp/v-at color-list 2
                ca $ persp/v-at color-list 3
              loop
                  i 0
                if (< i 12)
                  let
                      gi $ .unwrap-or (nth indices i) 0
                      g $ .unwrap-or (nth geo gi) ([] 0 0 0)
                      off $ * i 4
                    calcit.js/aset pos-buf off $ + px $ * (persp/v-at g 0) size
                    calcit.js/aset pos-buf (+ off 1)
                      + py $ * (persp/v-at g 1) size
                    calcit.js/aset pos-buf (+ off 2)
                      + pz $ * (persp/v-at g 2) size
                    calcit.js/aset pos-buf (+ off 3) 1
                    calcit.js/aset col-buf off cr
                    calcit.js/aset col-buf (+ off 1) cg
                    calcit.js/aset col-buf (+ off 2) cb
                    calcit.js/aset col-buf (+ off 3) ca
                    recur $ inc i
                  , &unit
              core-gpu/create-renderer $ js-object (:label label) (:topology |triangle-list) (:shader wgsl-widget-triangle) (:hitRegion hit-region) (:verticesLength 12)
                :vertices $ calcit.js/js-array pos-buf col-buf
                :attrsList $ calcit.js/js-array
                  js-object (:field |position) (:format |float32x4)
                  js-object (:field |color) (:format |float32x4)
                :indices js/null
                :getParams js/null
                :textures $ calcit.js/js-array
                :computeOptions js/null
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn String (List Number) Number (List Number) JsObject (-> JsObject) (:features :js-ffi :state)
        'calculate-drag-scale $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn calculate-drag-scale (pos-list look-dist s)
            let
                diff $ persp/v-sub pos-list @persp/*viewer-position
                r $ / (persp/v-dot diff look-dist) (persp/v-square look-dist)
                win $ js-cast js/window WindowHost
                scale-radio $ * (win :inner-width) 0.002 0.5
                screen-scale $ / (+ r s) (+ s 1)
              * (/ screen-scale scale-radio) (/ 1 @persp/*viewer-scale)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (List Number) (List Number) Number (-> Number) (:features :js-ffi :state)
        'comp-button $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-button (props on-click)
            let
                pv $ js-value:from props
                pos-js $ raw-prop pv |position
                pos-list $ decode-map-as (calcit.js/to-calcit-data pos-js) (List Number)
                size-val $ raw-prop pv |size
                size $ if (js-nullish? size-val) 20 $ contract/expect-number |size size-val
                color-val $ raw-prop pv |color
                color-list $ if (js-nullish? color-val) ([] 0.6 1 0.56 1)
                  decode-map-as (calcit.js/to-calcit-data color-val) (List Number)
                cb! $ js-cast on-click $ Fn JsObject JsValue (-> Unit) (:features :js-ffi)
                hit-region $ js-object (:position pos-js) (:radius size)
                  :onHit $ fn (e d)
                    fn-type $ Fn JsObject JsValue (-> Unit) (:features :js-ffi)
                    cb! e d
              build-octa-renderer |button pos-list size color-list hit-region
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject JsValue (-> JsObject) (:features :js-ffi :state)
        'comp-drag-point $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-drag-point (props on-move)
            let
                pv $ js-value:from props
                pos-js $ raw-prop pv |position
                pos-list $ decode-map-as (calcit.js/to-calcit-data pos-js) (List Number)
                size-val $ raw-prop pv |size
                size $ if (js-nullish? size-val) 20 $ contract/expect-number |size size-val
                ign-val $ raw-prop pv |ignoreMoving
                ignore-moving? $ if (js-nullish? ign-val) false $ contract/expect-bool |ignoreMoving ign-val
                color-val $ raw-prop pv |color
                color-list $ if (js-nullish? color-val) ([] 0.6 1 0.56 1)
                  decode-map-as (calcit.js/to-calcit-data color-val) (List Number)
                cb! $ js-cast on-move $ Fn JsObject JsValue (-> Unit) (:features :js-ffi)
                handle-drag! $ fn (x y d)
                  fn-type $ Fn Number Number JsValue (-> Unit) (:features :js-ffi :state)
                  let
                      prev @*drag-cache
                      dx $ - x $ persp/v-at prev 0
                      dy $ - (persp/v-at prev 1) y
                      look-dist $ persp/new-lookat-point
                      up @persp/*viewer-upward
                      right $ persp/v-scale (persp/v-cross up @persp/*viewer-forward) -1
                      ds $ calculate-drag-scale pos-list look-dist state/cone-back-scale
                      delta $ persp/v-scale
                        persp/v-add (persp/v-scale right dx) (persp/v-scale up dy)
                        , ds
                      next-pos $ persp/v-add pos-list delta
                    cb!
                      calcit.js/js-array (persp/v-at next-pos 0) (persp/v-at next-pos 1) (persp/v-at next-pos 2)
                      , d
                hit-region $ js-object (:position pos-js) (:radius size)
                  :onMousedown $ fn (e _d)
                    fn-type $ Fn JsObject JsValue (-> Unit) (:features :js-ffi :state)
                    let
                        ev $ js-cast e PointerXY
                      reset! *drag-cache $ [] (ev :client-x) (ev :client-y)
                      , &unit
                  :onMousemove $ if ignore-moving? (js-value:from js/undefined)
                    js-value:from $ fn (e d)
                      fn-type $ Fn JsObject JsValue (-> Unit) (:features :js-ffi :state)
                      let
                          ev $ js-cast e PointerXY
                          x $ ev :client-x
                          y $ ev :client-y
                        handle-drag! x y d
                        reset! *drag-cache $ [] x y
                        , &unit
                  :onMouseup $ fn (e d)
                    fn-type $ Fn JsObject JsValue (-> Unit) (:features :js-ffi :state)
                    let
                        ev $ js-cast e PointerXY
                      handle-drag! (ev :client-x) (ev :client-y) d
              build-octa-renderer |drag-point pos-list size color-list hit-region
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject JsValue (-> JsObject) (:features :js-ffi :state)
        'comp-flat-button $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-flat-button (props on-click)
            let
                pv $ js-value:from props
                pos-js $ raw-prop pv |position
                pos-list $ decode-map-as (calcit.js/to-calcit-data pos-js) (List Number)
                size-val $ raw-prop pv |size
                size $ if (js-nullish? size-val) 20 $ contract/expect-number |size size-val
                color-val $ raw-prop pv |color
                color-list $ if (js-nullish? color-val) ([] 0.6 1 0.56 1)
                  decode-map-as (calcit.js/to-calcit-data color-val) (List Number)
                cb! $ js-cast on-click $ Fn JsObject JsValue (-> Unit) (:features :js-ffi)
                indices $ [] 0 1 2 0 2 3 0 3 4 0 4 5 0 5 6 0 6 1
                pos-buf $ calcit.js/new js/Float32Array 72
                col-buf $ calcit.js/new js/Float32Array 72
                px $ persp/v-at pos-list 0
                py $ persp/v-at pos-list 1
                pz $ persp/v-at pos-list 2
                cr $ persp/v-at color-list 0
                cg $ persp/v-at color-list 1
                cb $ persp/v-at color-list 2
                ca $ persp/v-at color-list 3
              loop
                  i 0
                if (< i 18)
                  let
                      gi $ .unwrap-or (nth indices i) 0
                      off $ * i 4
                    calcit.js/aset pos-buf off px
                    calcit.js/aset pos-buf (+ off 1) py
                    calcit.js/aset pos-buf (+ off 2) pz
                    calcit.js/aset pos-buf (+ off 3) gi
                    calcit.js/aset col-buf off cr
                    calcit.js/aset col-buf (+ off 1) cg
                    calcit.js/aset col-buf (+ off 2) cb
                    calcit.js/aset col-buf (+ off 3) ca
                    recur $ inc i
                  , &unit
              core-gpu/create-renderer $ js-object (:label |flat-button) (:topology |triangle-list) (:shader wgsl-widget-flat-button)
                :hitRegion $ js-object (:position pos-js) (:radius size)
                  :onHit $ fn (e d)
                    fn-type $ Fn JsObject JsValue (-> Unit) (:features :js-ffi)
                    cb! e d
                :verticesLength 18
                :vertices $ calcit.js/js-array pos-buf col-buf
                :attrsList $ calcit.js/js-array
                  js-object (:field |position) (:format |float32x4)
                  js-object (:field |color) (:format |float32x4)
                :indices js/null
                :getParams $ fn ()
                  fn-type $ Fn (-> JsObject) (:features :js-ffi)
                  calcit.js/js-array size 0 0 0
                :textures $ calcit.js/js-array
                :computeOptions js/null
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject JsValue (-> JsObject) (:features :js-ffi :state)
        'comp-slider $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn comp-slider (props on-move)
            let
                pv $ js-value:from props
                pos-js $ raw-prop pv |position
                pos-list $ decode-map-as (calcit.js/to-calcit-data pos-js) (List Number)
                size-val $ raw-prop pv |size
                size $ if (js-nullish? size-val) 20 $ contract/expect-number |size size-val
                color-val $ raw-prop pv |color
                color-list $ if (js-nullish? color-val) ([] 0.6 1 0.56 1)
                  decode-map-as (calcit.js/to-calcit-data color-val) (List Number)
                cb! $ js-cast on-move $ Fn JsObject JsValue (-> Unit) (:features :js-ffi)
                handle-drag! $ fn (x y d)
                  fn-type $ Fn Number Number JsValue (-> Unit) (:features :js-ffi :state)
                  let
                      prev @*drag-cache
                      dx $ - x $ persp/v-at prev 0
                      dy $ - (persp/v-at prev 1) y
                    cb! (calcit.js/js-array dx dy) d
                hit-region $ js-object (:position pos-js) (:radius 20)
                  :onMousedown $ fn (e _d)
                    fn-type $ Fn JsObject JsValue (-> Unit) (:features :js-ffi :state)
                    let
                        ev $ js-cast e PointerXY
                      reset! *drag-cache $ [] (ev :client-x) (ev :client-y)
                      , &unit
                  :onMousemove $ fn (e d)
                    fn-type $ Fn JsObject JsValue (-> Unit) (:features :js-ffi :state)
                    let
                        ev $ js-cast e PointerXY
                        x $ ev :client-x
                        y $ ev :client-y
                      handle-drag! x y d
                      reset! *drag-cache $ [] x y
                      , &unit
                  :onMouseup $ fn (e d)
                    fn-type $ Fn JsObject JsValue (-> Unit) (:features :js-ffi :state)
                    let
                        ev $ js-cast e PointerXY
                      handle-drag! (ev :client-x) (ev :client-y) d
              build-octa-renderer |slider pos-list size color-list hit-region
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject JsValue (-> JsObject) (:features :js-ffi :state)
        'wgsl-widget-flat-button $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-widget-flat-button (inline-shader |widget-flat-button)
          :examples $ []
          :schema $ quote String
        'wgsl-widget-triangle $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-widget-triangle (inline-shader |widget-triangle)
          :examples $ []
          :schema $ quote String
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.core.widgets
          :require (lagopus.core.state :as state) (lagopus.core.perspective :as persp) (lagopus.core.gpu :as core-gpu)
            lagopus.config :refer $ inline-shader
            js-ffi.contract :as contract
            webgpu-ffi.types :refer $ WindowHost
            lagopus.core.gpu :refer $ raw-prop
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
                    match value
                      (Map m) m
                      _ $ {}
                  (:none) ({})
              assoc branch :cursor $ conj parent-cursor k
          :examples $ []
          :schema $ quote $ Fn (Map Tag StateValue) Tag
            -> $ Map Tag StateValue
        'StateValue $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defunion StateValue Bool Number String Tag quaternion.vector/V3 quaternion.complex/Complex (List StateValue) (Map Tag StateValue)
          :examples $ []
          :schema $ quote UnionDef
        'assoc-state-path $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn assoc-state-path (states path new-state)
            match (destruct-list path)
              (:none) states
              (:some k rest)
                if (empty? rest) (assoc states k new-state)
                  let
                      empty-map $ assert-type ({}) (Map Tag StateValue)
                      child $ match (get states k)
                        (:some value)
                          match value
                            (Map m) m
                            _ empty-map
                        (:none) empty-map
                    assoc states k $ assoc-state-path child rest new-state
          :examples $ []
          :schema $ quote $ Fn (Map Tag StateValue) (List Tag) StateValue
            -> $ Map Tag StateValue
        'update-states $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn update-states (store cursor new-state)
            let
                empty-states $ assert-type ({}) (Map Tag StateValue)
                current-states $ match (get store :states)
                  (:some value)
                    match value
                      (Map m) m
                      _ empty-states
                  (:none) empty-states
              assoc store :states $ assoc-state-path current-states (cursor.append :data) new-state
          :examples $ []
          :schema $ quote $ Fn (Map Tag StateValue) (List Tag) StateValue
            -> $ Map Tag StateValue
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.cursor
    'lagopus.dsl $ %{} 'FileEntry
      :defs $ {}
        'ShaderRecipe $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defstruct ShaderRecipe (:warp Tag) (:field Tag) (:optics Tag) (:palette Tag)
          :examples $ []
          :schema $ quote StructDef
        'compose-optical-wgsl $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn compose-optical-wgsl (r)
            let
                preamble "|#import optics::frame\n#import optics::params\n#import optics::math\n#import optics::sdf\nstruct Particle { pos: vec4f, vel: vec4f };\n@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;\n@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;\n@group(2) @binding(0) var scene_sampler: sampler;\n@group(2) @binding(1) var scene_tex: texture_2d<f32>;\n"
                compute-body "|@compute @workgroup_size(64) fn init_main(@builtin(global_invocation_id) gid: vec3u) {\n  let idx = gid.x; let n = arrayLength(&particles_out); if (idx >= n) { return; }\n  let fi = f32(idx); let phase = fi / f32(n);\n  let a = hash11(fi * 0.73) * TAU; let r = 110.0 + sqrt(hash11(fi * 1.37)) * 160.0;\n  let y = (hash11(fi * 2.11) - 0.5) * 190.0;\n  particles_out[idx] = Particle(vec4f(cos(a) * r, y, sin(a) * r, phase), vec4f(-sin(a) * 60.0, 0.0, cos(a) * 60.0, 1.8 + hash11(fi * 3.1) * 2.4));\n}\n@compute @workgroup_size(64) fn compute_main(@builtin(global_invocation_id) gid: vec3u) {\n  let idx = gid.x; let n = arrayLength(&particles_in); if (idx >= n) { return; }\n  let pt = particles_in[idx]; var pos = pt.pos.xyz; var vel = pt.vel.xyz;\n  let t = frame.time * p_speed(); let dt = clamp(frame.dt, 0.001, 0.033) * p_speed();\n  let f = dsl_force(pos, pt.pos.w, t);\n  vel = mix(vel, f, clamp(dt * 2.4, 0.0, 1.0)); pos += vel * dt;\n  let r = length(pos); if (r < 85.0 && r > 0.001) { pos = (pos / r) * 85.0; vel = reflect(vel, pos / r); }\n  if (r > 310.0) { pos = (pos / r) * 310.0; vel = reflect(vel, -(pos / r)); }\n  particles_out[idx] = Particle(vec4f(pos, pt.pos.w), vec4f(vel, pt.vel.w));\n}\n"
                render-body "|struct ParticleVertOut { @builtin(position) position: vec4f, @location(0) local_uv: vec2f, @location(1) color: vec3f, @location(2) alpha: f32 };\n@vertex fn particle_vert(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> ParticleVertOut {\n  var out: ParticleVertOut;\n  let c = array<vec2f, 6>(vec2f(-1.,-1.),vec2f(1.,-1.),vec2f(-1.,1.),vec2f(-1.,1.),vec2f(1.,-1.),vec2f(1.,1.))[vid % 6u];\n  let pt = particles_in[iid]; let speed = length(pt.vel.xyz);\n  let vd = select(frame.upward, pt.vel.xyz / speed, speed > 0.5);\n  let side = normalize(cross(frame.forward, vd) + frame.rightward * 0.001);\n  let proj = project_point(pt.pos.xyz + side * (c.x * pt.vel.w) + vd * (c.y * pt.vel.w * (1.2 + clamp(speed * 0.02, 0.0, 3.2))));\n  if (!proj.visible) { out.position = vec4f(2.0); out.alpha = 0.0; return out; }\n  out.position = vec4f(proj.ndc, 1.0); out.local_uv = c;\n  out.color = dsl_particle_color(pt.pos.w, speed, frame.time * p_speed()); out.alpha = 0.16;\n  return out;\n}\n@fragment fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {\n  let d2 = dot(in.local_uv, in.local_uv); if (d2 > 1.0) { discard; }\n  let a = (exp(-d2 * 4.5) + exp(-d2 * 16.0) * 0.6) * in.alpha;\n  return vec4f(in.color * a, a);\n}\nstruct FullscreenOut { @builtin(position) position: vec4f, @location(0) ndc: vec2f, @location(1) uv: vec2f };\n@vertex fn optics_vert(@builtin(vertex_index) vid: u32) -> FullscreenOut {\n  let p = array<vec2f, 3>(vec2f(-1.,-1.), vec2f(3.,-1.), vec2f(-1.,3.))[vid];\n  return FullscreenOut(vec4f(p, 0.0, 1.0), p, vec2f(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5));\n}\n"
              str preamble
                warp-wgsl $ :warp r
                field-wgsl $ :field r
                palette-wgsl $ :palette r
                , compute-body render-body $ optics-wgsl $ :optics r
          :examples $ []
          :schema $ quote $ Fn ShaderRecipe (-> String)
          :tests $ [] $ %{} 'TestEntry (:name |composes-valid-wgsl-entries)
            :code $ quote $ let
                code $ compose-optical-wgsl $ recipe :kaleido-fold :apollonian-attract :dual-refract :prism-fire
              assert= true $ .includes? code "|fn init_main("
              assert= true $ .includes? code "|fn compute_main("
              assert= true $ .includes? code "|fn dsl_warp("
              assert= true $ .includes? code "|fn optics_frag("
        'dsl-demo $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn dsl-demo (id title particle-count r)
            demo-spec id title :dsl-optics (compose-optical-wgsl r) particle-count false 135.0 $ [] (param-spec :ior "|折射率" 1.52 1.06 2.2 0.02) (param-spec :dispersion "|色散" 1.40 0.0 2.8 0.05) (param-spec :twist "|空间扭曲" 1.0 0.0 3.0 0.05) (param-spec :speed "|流速" 1.0 0.0 2.5 0.05) (param-spec :bounces "|折反次数" 8.0 2.0 10.0 1.0)
          :examples $ []
          :schema $ quote $ Fn Tag String Number ShaderRecipe (-> OpticalDemoSpec)
        'field-wgsl $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn field-wgsl (field)
            match field
              :apollonian-attract "|fn dsl_force(pos: vec3f, phase: f32, t: f32) -> vec3f {\n  let wp = dsl_warp(pos, t);\n  let ap = apollonian_aura(wp * 0.85, t);\n  let r = max(length(pos), 1.0);\n  let dir = pos / r;\n  let xz_len = max(length(pos.xz), 1.0);\n  let spin = vec3f(-pos.z / xz_len, 0.0, pos.x / xz_len);\n  let target_r = 125.0 + 95.0 * fract(phase * 5.0) + 25.0 * sin(ap.y * 8.0 + t);\n  return spin * 95.0 + (target_r - r) * dir * 1.4 + swirl_field(wp, t * 0.8) * 52.0;\n}\n"
              :chladni-wave "|fn dsl_force(pos: vec3f, phase: f32, t: f32) -> vec3f {\n  let wp = dsl_warp(pos, t);\n  let k = 0.016;\n  let wv = cos(wp.x * k * 2.0 + t * 0.3) * cos(wp.z * k * 2.0) + sin(wp.y * k * 1.8 - t * 0.2);\n  let g = vec3f(-sin(wp.x * k * 2.0 + t * 0.3), cos(wp.y * k * 1.8 - t * 0.2), -sin(wp.z * k * 2.0));\n  return -wv * g * 58.0 + swirl_field(wp, t * 0.6) * 34.0;\n}\n"
              _ "|fn dsl_force(pos: vec3f, phase: f32, t: f32) -> vec3f {\n  let wp = dsl_warp(pos, t);\n  let xz_len = max(length(pos.xz), 1.0);\n  let spin = vec3f(-pos.z / xz_len, 0.0, pos.x / xz_len);\n  return spin * 90.0 + swirl_field(wp, t * 0.75) * 48.0;\n}\n"
          :examples $ []
          :schema $ quote $ Fn Tag (-> String)
        'optics-wgsl $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn optics-wgsl (optics)
            match optics
              :dual-refract "|fn dsl_trace_channel(ro_in: vec3f, rd_in: vec3f, ior_val: f32, max_b: u32, t: f32) -> vec3f {\n  var ro = ro_in;\n  var rd = rd_in;\n  var th = vec3f(1.0);\n  var acc = vec3f(0.0);\n  for (var b = 0u; b < max_b; b++) {\n    var best_t = 1e9;\n    var kind = 0;\n    var hit_n = vec3f(0.0, 1.0, 0.0);\n    let hs = intersect_sphere(ro, rd, vec3f(0.0), 82.0);\n    if (hs.hit) {\n      let ct = select(hs.t_far, hs.t_near, hs.t_near > 0.4);\n      if (ct > 0.4 && ct < best_t) { best_t = ct; kind = 1; hit_n = normalize((ro + rd * ct)); }\n    }\n    let cav = intersect_mirror_cavity(ro, rd, 340.0);\n    if (cav.hit && cav.t < best_t) { best_t = cav.t; kind = 2; hit_n = cav.inward_normal; }\n    if (kind == 0) { break; }\n    let hp = ro + rd * best_t;\n    if (kind == 1) {\n      let ds = step_dielectric(rd, hit_n, ior_val);\n      let uv = clamp(world_to_uv(hp + ds.dir * 180.0), vec2f(0.002), vec2f(0.998));\n      let p = textureSampleLevel(scene_tex, scene_sampler, uv, 0.0).rgb;\n      let rim = hsl_to_rgb(fract(0.08 + f32(b) * 0.14 + t * 0.05), 0.9, 0.62) * pow(1.0 - max(dot(ds.face_normal, -rd), 0.0), 2.8);\n      acc += th * (p / (vec3f(1.0) + p * 0.5) * 0.35 + rim * 0.45);\n      th *= vec3f(0.88, 0.92, 0.98);\n      ro = hp + ds.dir * 0.6;\n      rd = ds.dir;\n    } else {\n      let rdir = reflect(rd, hit_n);\n      let uv = clamp(world_to_uv(hp + rdir * 210.0), vec2f(0.002), vec2f(0.998));\n      let p = textureSampleLevel(scene_tex, scene_sampler, uv, 0.5).rgb;\n      let ap = apollonian_aura(dsl_warp(hp * 0.5, t), t);\n      let aura = hsl_to_rgb(fract(0.55 + f32(b) * 0.12 + ap.y * 0.4), 0.9, 0.6) * exp(-ap.x * 4.2) * 0.35;\n      acc += th * (p / (vec3f(1.0) + p * 0.55) * 0.38 + aura);\n      th *= vec3f(0.76, 0.80, 0.88);\n      ro = hp + hit_n * 0.6;\n      rd = rdir;\n    }\n    if (max(th.r, max(th.g, th.b)) < 0.04) { break; }\n  }\n  return acc;\n}\n@fragment fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {\n  let t = frame.time * p_speed();\n  let ray = compute_camera_ray(in.ndc);\n  let raw_p = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;\n  let soft_p = raw_p / (vec3f(1.0) + raw_p * 0.45);\n  let max_b = u32(clamp(p_bounces(), 2.0, 10.0));\n  let ior = p_ior();\n  let disp = p_dispersion();\n  let cr = dsl_trace_channel(ray.origin, ray.dir, ior - disp * 0.08, max_b, t).r;\n  let cg = dsl_trace_channel(ray.origin, ray.dir, ior, max_b, t).g;\n  let cb = dsl_trace_channel(ray.origin, ray.dir, ior + disp * 0.10, max_b, t).b;\n  return vec4f(aces_tonemap(vec3f(cr, cg, cb) + soft_p * 0.45), 1.0);\n}\n"
              _ "|@fragment fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {\n  let raw_p = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;\n  return vec4f(aces_tonemap(raw_p / (vec3f(1.0) + raw_p * 0.4)), 1.0);\n}\n"
          :examples $ []
          :schema $ quote $ Fn Tag (-> String)
        'palette-wgsl $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn palette-wgsl (palette)
            match palette
              :prism-fire "|fn dsl_particle_color(phase: f32, speed: f32, t: f32) -> vec3f {\n  let h = fract(0.04 + 0.16 * sin(phase * 19.0 + t * 0.4) + clamp(speed * 0.002, 0.0, 0.28));\n  return hsl_to_rgb(h, 0.94, 0.60) * 0.62;\n}\n"
              :abyss "|fn dsl_particle_color(phase: f32, speed: f32, t: f32) -> vec3f {\n  let h = fract(0.48 + 0.18 * cos(phase * 13.0 - t * 0.3));\n  return hsl_to_rgb(h, 0.90, 0.58) * 0.62;\n}\n"
              _ "|fn dsl_particle_color(phase: f32, speed: f32, t: f32) -> vec3f {\n  let h = fract(phase * 3.0 + t * 0.08 + speed * 0.001);\n  return hsl_to_rgb(h, 0.90, 0.60) * 0.60;\n}\n"
          :examples $ []
          :schema $ quote $ Fn Tag (-> String)
        'recipe $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn recipe (warp field optics palette)
            ShaderRecipe :warp warp :field field :optics optics :palette palette
          :examples $ []
          :schema $ quote $ Fn Tag Tag Tag Tag (-> ShaderRecipe)
        'warp-wgsl $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn warp-wgsl (warp)
            match warp
              :helix-twist "|fn dsl_warp(p: vec3f, t: f32) -> vec3f {\n  let ang = p.y * 0.008 * p_twist() + t * 0.45;\n  let xz = rot2(p.xz, ang);\n  return vec3f(xz.x, p.y, xz.y);\n}\n"
              :kaleido-fold "|fn dsl_warp(p: vec3f, t: f32) -> vec3f {\n  let a = atan2(p.z, p.x);\n  let r = length(p.xz);\n  let seg = TAU / 6.0;\n  let folded = abs(((a + t * 0.25) % seg) - seg * 0.5) * (1.0 + 0.35 * p_twist());\n  return vec3f(cos(folded) * r, p.y, sin(folded) * r);\n}\n"
              :mobius-4d "|fn dsl_warp(p: vec3f, t: f32) -> vec3f {\n  let r2 = max(dot(p, p) * 0.00004, 0.25);\n  let inv = p / r2;\n  let xz = rot2(inv.xz, t * 0.3 * p_twist());\n  return mix(p, vec3f(xz.x, inv.y, xz.y), 0.35);\n}\n"
              _ "|fn dsl_warp(p: vec3f, t: f32) -> vec3f { return p; }\n"
          :examples $ []
          :schema $ quote $ Fn Tag (-> String)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.dsl
          :require $ lagopus.optics :refer $ OpticalDemoSpec ParamSpec param-spec demo-spec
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
                ctx-val $ calcit.js/js-await $ core-gpu/initialize-context!
              if (js-nullish? ctx-val) (raise "|WebGPU context initialization failed")
                let
                    ctx $ js-cast ctx-val Context
                  ctx :device
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Device) (:features :js-ffi :state) (:async)
        'load-texture! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn load-texture! (device url)
            let
                fetch! $ js-cast js/fetch $ Fn String (-> Response) (:async)
                decode! $ js-cast js/createImageBitmap $ Fn Blob (-> Bitmap) (:async)
                response $ calcit.js/js-await $ fetch! url
                blob $ calcit.js/js-await $ response .blob
                bitmap $ calcit.js/js-await $ decode! blob
                raw-tex $ core-gpu/create-texture-from-source
                  contract/expect-object |device $ js-value:from device
                  js-object (:source bitmap)
                    :w $ bitmap :width
                    :h $ bitmap :height
              js-cast raw-tex Texture
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Device String (-> Texture) (:features :js-ffi) (:async)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.gpu
          :require (lagopus.core.gpu :as core-gpu) (js-ffi.contract :as contract)
    'lagopus.main $ %{} 'FileEntry
      :defs $ {}
        '*store $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defref *store
            {}
              :states $ {}
              :tab :water-scatter
          :examples $ []
          :schema $ quote $ Ref (Map Tag lagopus.cursor/StateValue)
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
              if (not= next-store store)
                do (reset! *store next-store) (render-app!)
              , &unit
          :examples $ []
          :schema $ quote $ Fn DemoOp (-> Unit) (:features :io :state)
        'main! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn main! ()
            if
              and bloom? $ not $ mobile-info :any
              runtime/enable-bloom!
            if dev? $ calcit.js/load-console-formatter!
            calcit.js/js-await $ gpu/initialize-device!
            runtime/initialize-textures!
            reset-clear-color! $ .unwrap-or bg-color $ lagopus.config/ClearColor :rgba 0.18 0.2 0.36 1
            swap! *store assoc :tab $ optics/read-url-tab! :water-scatter optics-demos/all-valid-tab-ids
            render-app!
            runtime/start-controls!
            runtime/register-shader-result! handle-compilation
            browser/set-resize-handler! resize!
            runtime/reset-canvas! canvas
            runtime/setup-mouse! canvas
            runtime/paint!
            if remote-control? $ runtime/setup-remote!
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :io :js-ffi :state) (:async)
        'reload! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn reload! ()
            let
                show! $ js-cast hud! $ Fn String String (-> Unit)
              if (js-nullish? build-errors)
                do (lagopus.alias/clear-object-cache!) (optics-demos/clear-optical-cache!) (render-app!) (println |Reloaded.) (show! |ok~ |OK)
                show! |error $ str build-errors
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :io :js-ffi :state)
        'render-app! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn render-app! ()
            let
                store @*store
                tab $ match (get store :tab)
                  (:some value)
                    match value
                      (Tag t) t
                      _ :water-scatter
                  (:none) :water-scatter
                tree $ comp-container store
                active-optical $ match (optics-demos/get-or-create-optical-scene! tab)
                  (:some obj) (js-value:from obj)
                  (:none) (js-value:from js/null)
              runtime/render-tree! tree dispatch!
              runtime/paint!
              if (optics-demos/optical-tab? tab) (optics/start-animation!) (optics/stop-animation!)
              optics/sync-showcase-hud! optics-demos/all-hud-tabs tab active-optical $ fn (next-tab)
                fn-type $ Fn Tag (-> Unit) (:features :io :state)
                dispatch! $ DemoOp :tab next-tab
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :io :js-ffi :state)
        'resize! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn resize! (_event) (runtime/reset-canvas! canvas) (runtime/initialize-textures!) (runtime/paint!)
          :examples $ []
          :schema $ quote $ Fn JsObject (-> Unit) (:features :state)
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
            lagopus.optics :as optics
            lagopus.comp.optics-demos :as optics-demos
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
    'lagopus.optics $ %{} 'FileEntry
      :defs $ {}
        'HudTabItem $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defstruct HudTabItem (:id Tag) (:label String) (:group Tag)
          :examples $ []
          :schema $ quote StructDef
        'OpticalDemoSpec $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defstruct OpticalDemoSpec (:id Tag) (:title String) (:group Tag) (:shader String) (:particle-count Number) (:has-mesh? Bool) (:mesh-scale Number)
            :params $ List ParamSpec
          :examples $ []
          :schema $ quote StructDef
        'ParamSpec $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defstruct ParamSpec (:key Tag) (:label String) (:default Number) (:min Number) (:max Number) (:step Number)
          :examples $ []
          :schema $ quote StructDef
        'build-params-wgsl $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn build-params-wgsl (params)
            let
                header "|struct DemoParams {\n  data: array<vec4f, 8>,\n};\n@group(0) @binding(1) var<uniform> params: DemoParams;\n"
                getters $ map-indexed params $ fn (idx p)
                  fn-type $ Fn Number ParamSpec $ -> String
                  let
                      vec-idx $ floor $ / idx 4
                      lane $ wgsl-swizzle $ - idx (* vec-idx 4)
                      fn-name $ str |p_ $ to-string (:key p)
                    str "|fn " fn-name "|() -> f32 { return params.data[" vec-idx |]. lane "|; }\n"
              foldl getters header $ fn (acc line)
                fn-type $ Fn String String $ -> String
                str acc line
          :examples $ []
          :schema $ quote $ Fn (List ParamSpec) (-> String)
          :tests $ [] $ %{} 'TestEntry (:name |generates-named-param-getters)
            :code $ quote $ let
                code $ build-params-wgsl $ [] (param-spec :ior |IOR 1.5 1.0 2.0 0.05) (param-spec :speed |Speed 1.0 0.0 2.0 0.1)
              assert= true $ .includes? code "|fn p_ior() -> f32 { return params.data[0].x; }"
              assert= true $ .includes? code "|fn p_speed() -> f32 { return params.data[0].y; }"
        'create-optical-demo! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn create-optical-demo! (spec)
            let
                make-scene! $ js-cast createOpticalSceneV2 $ Fn JsObject (-> JsObject)
                shader $ inject-optics-snippets (:shader spec) (:params spec)
                gbuf-shader $ inject-optics-snippets wgsl-optics-mesh-gbuffer $ []
                js-params $ calcit.js/js-array & $ map (:params spec) param-spec->js
              contract/expect-object |optical-scene $ make-scene! $ js-object
                :demoId $ to-string $ :id spec
                :label $ :title spec
                :shader shader
                :mipShader wgsl-optics-mipmap
                :meshGbufferShader gbuf-shader
                :postFxShader wgsl-optics-postfx
                :volumeShader wgsl-optics-volume
                :particleCount $ :particle-count spec
                :hasMesh $ :has-mesh? spec
                :meshScale $ :mesh-scale spec
                :paramsSpec js-params
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn OpticalDemoSpec (-> JsObject) (:features :js-ffi)
        'demo-spec $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn demo-spec (id title group shader particle-count has-mesh? mesh-scale params)
            OpticalDemoSpec :id id :title title :group group :shader shader :particle-count particle-count :has-mesh? has-mesh? :mesh-scale mesh-scale :params params
          :examples $ []
          :schema $ quote $ Fn Tag String Tag String Number Bool Number (List ParamSpec) (-> OpticalDemoSpec)
        'dispose-all-scenes! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn dispose-all-scenes! ()
            let
                invoke! $ js-cast disposeAllOpticalScenes $ Fn (-> Unit)
              invoke!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi)
        'find-demo $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn find-demo (demos tab)
            foldl demos
              assert-type None $ Option OpticalDemoSpec
              fn (acc spec)
                fn-type $ Fn (Option OpticalDemoSpec) OpticalDemoSpec $ -> (Option OpticalDemoSpec)
                match acc
                  (:some _) acc
                  (:none)
                    if
                      = (:id spec) tab
                      Some spec
                      , None
          :examples $ []
          :schema $ quote $ Fn (List OpticalDemoSpec) Tag
            -> $ Option OpticalDemoSpec
          :tests $ [] $ %{} 'TestEntry (:name |finds-demo-by-id)
            :code $ quote $ let
                demos $ []
                  optical-demo :a |DemoA |shader-a 1024 $ []
                  mesh-demo :b |DemoB |shader-b 2048 120.0 $ []
              assert= true $ match (find-demo demos :b)
                (:some spec)
                  and
                    = (:title spec) |DemoB
                    :has-mesh? spec
                (:none) false
              assert= true $ match (find-demo demos :missing)
                (:none) true
                (:some _) false
        'hud-tab $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn hud-tab (id label group) (HudTabItem :id id :label label :group group)
          :examples $ []
          :schema $ quote $ Fn Tag String Tag (-> HudTabItem)
        'hud-tab->js $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn hud-tab->js (item)
            js-object
              :id $ to-string $ :id item
              :label $ :label item
              :group $ to-string $ :group item
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn HudTabItem (-> JsObject) (:features :js-ffi)
        'inject-optics-snippets $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn inject-optics-snippets (code params)
            -> code
              browser/replace-first "|#import optics::params" $ build-params-wgsl params
              browser/replace-first "|#import optics::frame" wgsl-optics-frame
              browser/replace-first "|#import optics::math" wgsl-optics-math
              browser/replace-first "|#import optics::sdf" wgsl-optics-sdf
              browser/replace-first "|#import optics::mesh" wgsl-optics-mesh
              browser/replace-first "|#import optics::volume" wgsl-optics-volume-read
              browser/replace-first "|#import optics::cards" wgsl-optics-cards
              inject-shader-snippets
          :examples $ []
          :schema $ quote $ Fn String (List ParamSpec) (-> String)
        'mesh-demo $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn mesh-demo (id title shader particle-count mesh-scale params)
            demo-spec id title :mesh-optics shader particle-count true mesh-scale params
          :examples $ []
          :schema $ quote $ Fn Tag String String Number Number (List ParamSpec) (-> OpticalDemoSpec)
        'optical-demo $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn optical-demo (id title shader particle-count params)
            demo-spec id title :optics shader particle-count false 135.0 params
          :examples $ []
          :schema $ quote $ Fn Tag String String Number (List ParamSpec) (-> OpticalDemoSpec)
        'param-spec $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn param-spec (key label default-val min-val max-val step-val)
            ParamSpec :key key :label label :default default-val :min min-val :max max-val :step step-val
          :examples $ []
          :schema $ quote $ Fn Tag String Number Number Number Number (-> ParamSpec)
        'param-spec->js $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn param-spec->js (p)
            js-object
              :key $ to-string $ :key p
              :label $ :label p
              :default $ :default p
              :min $ :min p
              :max $ :max p
              :step $ :step p
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn ParamSpec (-> JsObject) (:features :js-ffi)
        'read-url-tab! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn read-url-tab! (fallback valid-tabs)
            let
                read! $ js-cast readUrlTab $ Fn String JsObject (-> String)
                js-ids $ calcit.js/js-array & $ map valid-tabs
                  fn (t)
                    fn-type $ Fn Tag $ -> String
                    to-string t
              to-tag $ read! (to-string fallback) js-ids
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Tag (List Tag) (-> Tag) (:features :js-ffi)
        'start-animation! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn start-animation! ()
            let
                invoke! $ js-cast startAnimationLoop $ Fn (-> Unit)
              invoke!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi)
        'stop-animation! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn stop-animation! ()
            let
                invoke! $ js-cast stopAnimationLoop $ Fn (-> Unit)
              invoke!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi)
        'sync-showcase-hud! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn sync-showcase-hud! (tabs active-tab active-obj on-select)
            let
                sync! $ js-cast syncShowcaseHud $ Fn JsObject String JsValue
                  Fn String (-> Unit) (:features :io :state)
                  -> Unit
                js-tabs $ calcit.js/js-array & $ map tabs hud-tab->js
              sync! js-tabs (to-string active-tab) active-obj $ fn (tab-name)
                fn-type $ Fn String (-> Unit) (:features :io :state)
                on-select $ to-tag tab-name
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (List HudTabItem) Tag JsValue
            Fn Tag (-> Unit) (:features :io :state)
            -> Unit
            :features :io :js-ffi :state
        'wgsl-optics-cards $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-optics-cards (inline-shader |optics-cards)
          :examples $ []
          :schema $ quote String
        'wgsl-optics-frame $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-optics-frame (inline-shader |optics-frame)
          :examples $ []
          :schema $ quote String
        'wgsl-optics-math $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-optics-math (inline-shader |optics-math)
          :examples $ []
          :schema $ quote String
        'wgsl-optics-mesh $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-optics-mesh (inline-shader |optics-mesh)
          :examples $ []
          :schema $ quote String
        'wgsl-optics-mesh-gbuffer $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-optics-mesh-gbuffer (inline-shader |optics-mesh-gbuffer)
          :examples $ []
          :schema $ quote String
        'wgsl-optics-mipmap $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-optics-mipmap (inline-shader |optics-mipmap)
          :examples $ []
          :schema $ quote String
        'wgsl-optics-postfx $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-optics-postfx (inline-shader |optics-postfx)
          :examples $ []
          :schema $ quote String
        'wgsl-optics-sdf $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-optics-sdf (inline-shader |optics-sdf)
          :examples $ []
          :schema $ quote String
        'wgsl-optics-volume $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-optics-volume (inline-shader |optics-volume)
          :examples $ []
          :schema $ quote String
        'wgsl-optics-volume-read $ %{} 'CodeEntry (:doc |)
          :code $ quote $ def wgsl-optics-volume-read (inline-shader |optics-volume-read)
          :examples $ []
          :schema $ quote String
        'wgsl-swizzle $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn wgsl-swizzle (lane)
            if (= lane 0) |x $ if (= lane 1) |y $ if (= lane 2) |z |w
          :examples $ []
          :schema $ quote $ Fn Number (-> String)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.optics
          :require
            |../runtime/optics-host.mjs :refer $ createOpticalSceneV2 startAnimationLoop stopAnimationLoop disposeAllOpticalScenes readUrlTab syncShowcaseHud
            lagopus.camera-rig :as camera-rig
            lagopus.config :refer $ inline-shader
            lagopus.browser :as browser
            lagopus.alias :refer $ inject-shader-snippets
            js-ffi.contract :as contract
    'lagopus.runtime $ %{} 'FileEntry
      :defs $ {}
        'enable-bloom! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn enable-bloom! () (core-gpu/enable-bloom!)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi :state)
        'initialize-textures! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn initialize-textures! () (core-gpu/initialize-canvas-textures!)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi :state)
        'load-gamepad! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn load-gamepad! () (core-events/load-gamepad-control!)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi)
        'paint! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn paint! () (core-gpu/paint-lagopus-tree!)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi :state)
        'register-shader-result! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn register-shader-result! (handler)
            core-events/register-shader-result! $ js-value:from handler
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn
            Fn CompilationInfo String $ -> Unit
            -> Unit
            :features :js-ffi
        'render-tree! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn render-tree! (tree dispatch!)
            core-gpu/render-lagopus-tree! tree $ js-value:from dispatch!
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn JsObject
            Fn Op (-> Unit) (:features :io :state)
            -> Unit
            :generics Op
            :features :io :js-ffi :state
        'reset-canvas! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn reset-canvas! (canvas)
            core-gpu/reset-canvas-size! $ contract/expect-object |canvas $ js-value:from canvas
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Canvas (-> Unit) (:features :js-ffi)
        'setup-mouse! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn setup-mouse! (canvas)
            core-events/setup-mouse-events! $ contract/expect-object |canvas $ js-value:from canvas
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Canvas (-> Unit) (:features :js-ffi :state)
        'setup-remote! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn setup-remote! () (core-events/setup-remote-control!)
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi)
        'start-controls! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn start-controls! ()
            ; Touch-screen joystick overlay removed; camera & UI are controlled via Gamepad + mouse click/drag.
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn (-> Unit) (:features :js-ffi :state)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.runtime
          :require (lagopus.core.gpu :as core-gpu) (lagopus.core.events :as core-events)
            lagopus.browser :refer $ Canvas
            js-ffi.contract :as contract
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
            :names $ {} (:line-num |lineNum) (:line-pos |linePos) (:message |message)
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
                messages $ info :messages
              match
                js-nullish->option $ messages .at 0
                (:some error)
                  let
                      line-num $ error :line-num
                      line-pos $ error :line-pos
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
                          , "|^ " $ error :message
                      show! $ js-cast hud! $ Fn String String (-> Unit)
                    js-shared/console-error! $ str "|WGSL Error:" &newline message
                    show! |error $ str "|WGSL Errors:" &newline message
                (:none) &unit
            , &unit
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn CompilationInfo String (-> Unit) (:features :js-ffi)
        'reset-clear-color! $ %{} 'CodeEntry (:doc |)
          :code $ quote $ defn reset-clear-color! (color)
            let
                host-color $ if (enum? color)
                  match color
                    (:rgba r g b a)
                      js-object
                        :r $ decode-map-as r 'Number
                        :g $ decode-map-as g 'Number
                        :b $ decode-map-as b 'Number
                        :a $ decode-map-as a 'Number
                    _ $ raise $ str "|unknown color: " color
                  contract/expect-object |clear-color $ calcit.js/to-js-data color
              core-state/set-clear-color! $ js-value:from host-color
          :examples $ []
          :ffi $ {} (:backend :js) (:target :browser)
          :schema $ quote $ Fn Color (-> Unit) (:generics Color) (:features :js-ffi :state) (:open :decode)
      :ns $ %{} 'NsEntry (:doc |)
        :code $ quote $ ns lagopus.util
          :require (|bottom-tip :default hud!) (lagopus.core.state :as core-state) (js-ffi.contract :as contract) (js-ffi.shared :as js-shared)
