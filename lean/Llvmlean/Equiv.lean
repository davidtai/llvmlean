/-
  Equivalence of two kernels for every value model.
-/
import Llvmlean.Sem

namespace Llvmlean

/-! ## Maps over the float carrier -/

section Maps
variable {F G : Type}

mutual
/-- Applies `h` to every float inside a value. -/
def Val.map (h : F → G) : Val F → Val G
  | .int w v => .int w v
  | .flt t x => .flt t (h x)
  | .ptr r off => .ptr r off
  | .vec xs => .vec (Val.mapList h xs)
  | .poison => .poison
  termination_by structural v => v

def Val.mapList (h : F → G) : List (Val F) → List (Val G)
  | [] => []
  | x :: xs => Val.map h x :: Val.mapList h xs
  termination_by structural xs => xs
end

def Cell.map (h : F → G) : Cell F → Cell G
  | .empty => .empty
  | .cont => .cont
  | .val t v => .val t (v.map h)

def Region.map (h : F → G) (r : Region F) : Region G :=
  { space := r.space, base := r.base, cells := r.cells.map (Cell.map h), readonly := r.readonly,
    writeonly := r.writeonly, noAddr := r.noAddr, writer := r.writer, readers := r.readers }

def Mem.map (h : F → G) (mem : Mem F) : Mem G := Array.map (Region.map h) mem

def Status.map (h : F → G) : Status F → Status G
  | .run => .run
  | .coll d p args => .coll d p (args.map (Val.map h))
  | .bar f => .bar f
  | .done => .done

def Thread.map (h : F → G) (th : Thread F) : Thread G :=
  { tid := th.tid, blk := th.blk, pc := th.pc, regs := th.regs.map (Option.map (Val.map h)),
    status := th.status.map h, arrivals := th.arrivals }

def Launch.map (h : F → G) (l : Launch F) : Launch G :=
  { lsize := l.lsize, tgid := l.tgid, regions := l.regions.map (Region.map h) }

end Maps

end Llvmlean

namespace Llvmlean.Equiv
open Llvmlean

variable {F G H : Type}

/-! ## Functor laws and simp lemmas for the maps -/

@[simp] theorem Val.mapList_eq (h : F → G) (xs : List (Val F)) : Val.mapList h xs = xs.map (Val.map h) := by
  induction xs with
  | nil => rfl
  | cons x xs ih => simp [Val.mapList, ih]

@[simp] theorem Val.map_int (h : F → G) (w v : Nat) : (Val.int w v : Val F).map h = .int w v := rfl
@[simp] theorem Val.map_flt (h : F → G) (t : FTy) (x : F) : (Val.flt t x).map h = .flt t (h x) := rfl
@[simp] theorem Val.map_ptr (h : F → G) (r : Nat) (off : Int) : (Val.ptr r off : Val F).map h = .ptr r off := rfl
@[simp] theorem Val.map_vec (h : F → G) (xs : List (Val F)) : (Val.vec xs).map h = .vec (xs.map (Val.map h)) := by
  simp [Val.map]
@[simp] theorem Val.map_poison (h : F → G) : (Val.poison : Val F).map h = .poison := rfl

mutual
theorem Val.map_id' : ∀ v : Val F, v.map id = v
  | .int .. | .flt .. | .ptr .. | .poison => rfl
  | .vec xs => by simp only [Val.map_vec]; rw [Val.mapList_id' xs]
theorem Val.mapList_id' : ∀ xs : List (Val F), xs.map (Val.map id) = xs
  | [] => rfl
  | x :: xs => by simp only [List.map_cons]; rw [Val.map_id' x, Val.mapList_id' xs]
end

mutual
theorem Val.map_comp' (g : G → H) (h : F → G) : ∀ v : Val F, (v.map h).map g = v.map (g ∘ h)
  | .int .. | .flt .. | .ptr .. | .poison => rfl
  | .vec xs => by simp only [Val.map_vec]; rw [Val.mapList_comp' g h xs]
theorem Val.mapList_comp' (g : G → H) (h : F → G) :
    ∀ xs : List (Val F), (xs.map (Val.map h)).map (Val.map g) = xs.map (Val.map (g ∘ h))
  | [] => rfl
  | x :: xs => by simp only [List.map_cons]; rw [Val.map_comp' g h x, Val.mapList_comp' g h xs]
end

mutual
@[simp] theorem Val.hasTy_map (h : F → G) : ∀ (v : Val F) (t : Ty), (v.map h).hasTy t = v.hasTy t
  | .int .., t | .ptr .., t | .poison, t => by cases t <;> simp [Val.hasTy]
  | .flt ft _, t => by cases ft <;> cases t <;> simp [Val.hasTy]
  | .vec xs, t => by
    cases t <;> simp only [Val.map_vec, Val.hasTy, List.length_map] <;> rw [Val.allTy_map h xs]
theorem Val.allTy_map (h : F → G) : ∀ (xs : List (Val F)) (t : Ty), Val.allTy (xs.map (Val.map h)) t = Val.allTy xs t
  | [], _ => rfl
  | x :: xs, t => by simp only [List.map_cons, Val.allTy]; rw [Val.hasTy_map h x, Val.allTy_map h xs]
end

mutual
@[simp] theorem Val.hasPoison_map (h : F → G) : ∀ v : Val F, (v.map h).hasPoison = v.hasPoison
  | .int .. | .flt .. | .ptr .. | .poison => rfl
  | .vec xs => by simp only [Val.map_vec, Val.hasPoison]; rw [Val.anyPoison_map h xs]
theorem Val.anyPoison_map (h : F → G) : ∀ xs : List (Val F), Val.anyPoison (xs.map (Val.map h)) = Val.anyPoison xs
  | [] => rfl
  | x :: xs => by simp only [List.map_cons, Val.anyPoison]; rw [Val.hasPoison_map h x, Val.anyPoison_map h xs]
end

@[simp] theorem poisonOf_map (h : F → G) (t : Ty) : (poisonOf t : Val F).map h = poisonOf t := by
  cases t <;> simp [poisonOf]

@[simp] theorem Cell.map_empty (h : F → G) : (Cell.empty : Cell F).map h = .empty := rfl
@[simp] theorem Cell.map_cont (h : F → G) : (Cell.cont : Cell F).map h = .cont := rfl
@[simp] theorem Cell.map_val (h : F → G) (t : Ty) (v : Val F) : (Cell.val t v).map h = .val t (v.map h) := rfl

theorem Cell.map_id' (c : Cell F) : c.map id = c := by
  cases c <;> simp [Val.map_id']

theorem Cell.map_comp' (g : G → H) (h : F → G) (c : Cell F) : (c.map h).map g = c.map (g ∘ h) := by
  cases c <;> simp [Val.map_comp']

@[simp] theorem Region.map_space (h : F → G) (r : Region F) : (r.map h).space = r.space := rfl
@[simp] theorem Region.map_base (h : F → G) (r : Region F) : (r.map h).base = r.base := rfl
@[simp] theorem Region.map_cells (h : F → G) (r : Region F) : (r.map h).cells = r.cells.map (Cell.map h) := rfl
@[simp] theorem Region.map_readonly (h : F → G) (r : Region F) : (r.map h).readonly = r.readonly := rfl
@[simp] theorem Region.map_writeonly (h : F → G) (r : Region F) : (r.map h).writeonly = r.writeonly := rfl
@[simp] theorem Region.map_noAddr (h : F → G) (r : Region F) : (r.map h).noAddr = r.noAddr := rfl
@[simp] theorem Region.map_writer (h : F → G) (r : Region F) : (r.map h).writer = r.writer := rfl
@[simp] theorem Region.map_readers (h : F → G) (r : Region F) : (r.map h).readers = r.readers := rfl

theorem Region.map_id' (r : Region F) : r.map id = r := by
  have : Cell.map (id : F → F) = id := funext Cell.map_id'
  simp [Region.map, this]

theorem Region.map_comp' (g : G → H) (h : F → G) (r : Region F) : (r.map h).map g = r.map (g ∘ h) := by
  have : Cell.map g ∘ Cell.map h = Cell.map (g ∘ h) := funext (Cell.map_comp' g h)
  simp [Region.map, this]

theorem Mem.map_id' (mem : Mem F) : Mem.map id mem = mem := by
  have : Region.map (id : F → F) = id := funext Region.map_id'
  simp [Mem.map, this]

theorem Mem.map_comp' (g : G → H) (h : F → G) (mem : Mem F) :
    Mem.map g (Mem.map h mem) = Mem.map (g ∘ h) mem := by
  have : Region.map g ∘ Region.map h = Region.map (g ∘ h) := funext (Region.map_comp' g h)
  simp [Mem.map, this]

@[simp] theorem Mem.getElem?_map (h : F → G) (mem : Mem F) (r : Nat) :
    (Mem.map h mem)[r]? = (mem[r]?).map (Region.map h) := by
  simp [Mem.map]

@[simp] theorem Mem.size_map (h : F → G) (mem : Mem F) : (Mem.map h mem).size = mem.size := by
  simp [Mem.map]

@[simp] theorem Mem.map_setIfInBounds (h : F → G) (mem : Mem F) (r : Nat) (reg : Region F) :
    Mem.map h (mem.setIfInBounds r reg) = (Mem.map h mem).setIfInBounds r (reg.map h) := by
  simp [Mem.map]

@[simp] theorem Status.map_run (h : F → G) : (Status.run : Status F).map h = .run := rfl
@[simp] theorem Status.map_coll (h : F → G) d p (args : List (Val F)) :
    (Status.coll d p args).map h = .coll d p (args.map (Val.map h)) := rfl
@[simp] theorem Status.map_bar (h : F → G) f : (Status.bar f : Status F).map h = .bar f := rfl
@[simp] theorem Status.map_done (h : F → G) : (Status.done : Status F).map h = .done := rfl

@[simp] theorem Status.isDone_map (h : F → G) (s : Status F) : (s.map h).isDone = s.isDone := by
  cases s <;> rfl

@[simp] theorem Thread.map_tid (h : F → G) (th : Thread F) : (th.map h).tid = th.tid := rfl
@[simp] theorem Thread.map_blk (h : F → G) (th : Thread F) : (th.map h).blk = th.blk := rfl
@[simp] theorem Thread.map_pc (h : F → G) (th : Thread F) : (th.map h).pc = th.pc := rfl
@[simp] theorem Thread.map_regs (h : F → G) (th : Thread F) :
    (th.map h).regs = th.regs.map (Option.map (Val.map h)) := rfl
@[simp] theorem Thread.map_status (h : F → G) (th : Thread F) : (th.map h).status = th.status.map h := rfl
@[simp] theorem Thread.map_loc (h : F → G) (th : Thread F) : (th.map h).loc = th.loc := rfl
@[simp] theorem Thread.map_arrivals (h : F → G) (th : Thread F) : (th.map h).arrivals = th.arrivals := rfl

@[simp] theorem Launch.map_lsize (h : F → G) (l : Launch F) : (l.map h).lsize = l.lsize := rfl
@[simp] theorem Launch.map_tgid (h : F → G) (l : Launch F) : (l.map h).tgid = l.tgid := rfl
@[simp] theorem Launch.map_regions (h : F → G) (l : Launch F) : (l.map h).regions = l.regions.map (Region.map h) := rfl

/-! ## Value models and homomorphisms -/

/-- A float model whose operations are pure functions of their operands: no monad and no
    instruction location. -/
structure ValueModel (F : Type) where
  lit : FTy → Nat → F
  bin : FBin → FTy → F → F → F
  neg : FTy → F → F
  ext : FTy → FTy → F → F
  trunc : FTy → FTy → F → F
  ofUInt : FTy → Nat → Nat → F
  ofSInt : FTy → Nat → Nat → F
  call : Prim → List F → F
  simdSum : FTy → List (Option F) → F
  simdBroadcast : FTy → List (Option F) → Nat → F

/-- The interpreter model of a value model: every operation ignores its location. -/
def ValueModel.toModel (V : ValueModel F) : FloatModel Id F where
  lit t b := pure (V.lit t b)
  bin _ op t a b := pure (V.bin op t a b)
  neg _ t a := pure (V.neg t a)
  ext _ s d a := pure (V.ext s d a)
  trunc _ s d a := pure (V.trunc s d a)
  ofUInt _ t w n := pure (V.ofUInt t w n)
  ofSInt _ t w n := pure (V.ofSInt t w n)
  call _ p xs := pure (V.call p xs)
  simdSum _ t lanes := pure (V.simdSum t lanes)
  simdBroadcast _ t lanes k := pure (V.simdBroadcast t lanes k)

/-- `h` commutes with every operation of the two models. (Stated through `Id.run`, the form the
    interpreter's `do` blocks take after `simp`.) -/
structure Hom (M : FloatModel Id F) (N : FloatModel Id G) (h : F → G) : Prop where
  lit : ∀ t b, (N.lit t b).run = h (M.lit t b).run
  bin : ∀ loc op t x y, (N.bin loc op t (h x) (h y)).run = h (M.bin loc op t x y).run
  neg : ∀ loc t x, (N.neg loc t (h x)).run = h (M.neg loc t x).run
  ext : ∀ loc s d x, (N.ext loc s d (h x)).run = h (M.ext loc s d x).run
  trunc : ∀ loc s d x, (N.trunc loc s d (h x)).run = h (M.trunc loc s d x).run
  ofUInt : ∀ loc t w n, (N.ofUInt loc t w n).run = h (M.ofUInt loc t w n).run
  ofSInt : ∀ loc t w n, (N.ofSInt loc t w n).run = h (M.ofSInt loc t w n).run
  call : ∀ loc p xs, (N.call loc p (xs.map h)).run = h (M.call loc p xs).run
  simdSum : ∀ loc t lanes, (N.simdSum loc t (lanes.map (Option.map h))).run = h (M.simdSum loc t lanes).run
  simdBroadcast : ∀ loc t lanes k,
    (N.simdBroadcast loc t (lanes.map (Option.map h)) k).run = h (M.simdBroadcast loc t lanes k).run

/-! ## Monad plumbing

Every naturality statement has the form `y = φ <$> x`: the computation on mapped inputs is the
original computation with its result mapped (errors unchanged). -/

section Plumbing
variable {m : Type → Type} [Monad m] [LawfulMonad m] {α β γ δ ε : Type}

theorem nat_bind (φ : α → β) {ψ : γ → δ} {x : m α} {y : m β} {k : α → m γ} {k' : β → m δ}
    (hxy : y = φ <$> x) (hk : ∀ a, k' (φ a) = ψ <$> k a) : y >>= k' = ψ <$> (x >>= k) := by
  subst hxy
  simp only [bind_map_left, map_bind, hk]

theorem nat_bind_same {ψ : γ → δ} {x : m α} {k : α → m γ} {k' : α → m δ}
    (hk : ∀ a, k' a = ψ <$> k a) : x >>= k' = ψ <$> (x >>= k) := by
  rw [map_bind]; exact congrArg _ (funext hk)

theorem nat_pure {ψ : γ → δ} {a : γ} {b : δ} (hb : b = ψ a) : (pure b : m δ) = ψ <$> pure a := by
  simp [hb]

/-- `ForInStep.map`. -/
def stepMap (φ : β → γ) : ForInStep β → ForInStep γ
  | .done b => .done (φ b)
  | .yield b => .yield (φ b)

theorem forIn_nat (φ : β → γ) {f : α → β → m (ForInStep β)} {g : α → γ → m (ForInStep γ)}
    (hfg : ∀ a s, g a (φ s) = stepMap φ <$> f a s) :
    ∀ (xs : List α) (b : β), forIn xs (φ b) g = φ <$> forIn xs b f
  | [], b => by simp
  | a :: xs, b => by
    simp only [List.forIn_cons, hfg, bind_map_left, map_bind]
    congr 1; funext s
    cases s with
    | done s => simp [stepMap]
    | yield s => simp only [stepMap]; exact forIn_nat φ hfg xs s

theorem forIn_nat' (φ : β → γ) {f : α → β → m (ForInStep β)} {g : α → γ → m (ForInStep γ)}
    (xs : List α) (b : β) {c : γ} (hc : c = φ b) (hfg : ∀ a s, g a (φ s) = stepMap φ <$> f a s) :
    forIn xs c g = φ <$> forIn xs b f := by
  subst hc; exact forIn_nat φ hfg xs b

/-- `forIn_nat'` over a mapped list. -/
theorem forIn_nat2 {α' : Type} (ψ : α → α') (φ : β → γ) {f : α → β → m (ForInStep β)}
    {g : α' → γ → m (ForInStep γ)} (xs : List α) {ys : List α'} (hys : ys = xs.map ψ) (b : β) {c : γ}
    (hc : c = φ b) (hfg : ∀ a s, g (ψ a) (φ s) = stepMap φ <$> f a s) :
    forIn ys c g = φ <$> forIn xs b f := by
  subst hys hc; rw [List.forIn_map]; exact forIn_nat φ hfg xs b

end Plumbing

@[simp] theorem Except.throw_bind' {ε α β : Type} (e : ε) (f : α → Except ε β) :
    (throw e : Except ε α) >>= f = throw e := rfl
@[simp] theorem Except.map_throw' {ε α β : Type} (e : ε) (f : α → β) :
    f <$> (throw e : Except ε α) = throw e := rfl
@[simp] theorem ExceptT.lift_id {ε α : Type} (x : Id α) :
    (MonadLiftT.monadLift x : ExceptT ε Id α) = pure x.run := rfl

theorem ite_nat {β γ : Type} {c : Prop} [Decidable c] {a b : β} {a' b' : γ} {ψ : γ → β}
    (h1 : c → a = ψ a') (h2 : ¬c → b = ψ b') : (if c then a else b) = ψ (if c then a' else b') := by
  by_cases hc : c
  · rw [if_pos hc, if_pos hc]; exact h1 hc
  · rw [if_neg hc, if_neg hc]; exact h2 hc

/-! ## Naturality of the memory operations -/

section MemOps
variable (h : F → G)

theorem access_map (mem : Mem F) (p : Val F) (size align : Nat) :
    access (Mem.map h mem) (p.map h) size align =
      (fun x : Nat × Region F × Nat => (x.1, x.2.1.map h, x.2.2)) <$> access mem p size align := by
  cases p with
  | ptr r off =>
    simp only [access, Val.map_ptr, Mem.getElem?_map]
    cases mem[r]? with
    | none => rfl
    | some reg =>
      simp only [Option.map_some, Region.map_cells, Array.size_map, Region.map_base]
      split
      · rfl
      · split <;> rfl
  | _ => rfl

theorem noteRead_map (r : Region F) (pos tid : Nat) :
    (r.map h).noteRead pos tid = Region.map h <$> r.noteRead pos tid := by
  simp only [Region.noteRead, Region.map_writer, Region.map_readers]
  split
  · split <;> rfl
  · rfl

theorem noteWrite_map (r : Region F) (pos tid : Nat) :
    (r.map h).noteWrite pos tid = Region.map h <$> r.noteWrite pos tid := by
  simp only [Region.noteWrite, Region.map_writer, Region.map_readers]
  split
  · split <;> rfl
  · split <;> rfl

theorem load_map (mem : Mem F) (tid : Nat) (t : Ty) (p : Val F) (align : Nat) :
    load (Mem.map h mem) tid t (p.map h) align =
      (fun x : Mem F × Val F => (Mem.map h x.1, x.2.map h)) <$> load mem tid t p align := by
  unfold load
  split
  · refine nat_bind _ (access_map h mem p _ align) ?_
    rintro ⟨r, reg, o⟩
    dsimp only
    simp only [Region.map_writeonly]
    by_cases hw : reg.writeonly = true
    · simp only [if_pos hw, Except.throw_bind', Except.map_throw']
    simp only [if_neg hw]
    refine nat_bind_same fun parts => ?_
    refine nat_bind (fun s : Region F × List (Val F) => (s.1.map h, s.2.map (Val.map h)))
      (forIn_nat' _ parts (reg, []) rfl ?_) ?_
    · rintro ⟨d, e⟩ ⟨reg', vals⟩
      dsimp only
      simp only [Region.map_cells, Array.getElem?_map]
      cases reg'.cells[o + d]? with
      | none => rfl
      | some c =>
        cases c with
        | empty => rfl
        | cont => rfl
        | val e' v =>
          dsimp only [Option.map_some, Cell.map_val]
          split
          · rfl
          · simp only [noteRead_map, bind_map_left, map_bind]
            congr 1; funext reg''
            simp [stepMap]
    · rintro ⟨reg', vals⟩
      dsimp only
      cases t with
      | vec n e => simp
      | _ =>
        rcases vals with _ | ⟨v, _ | ⟨v', vals⟩⟩ <;> simp
  · rfl

/- The two cell tests of `store`, stated on its own matchers (a `match` written here would
   elaborate to a different auxiliary matcher, so `simp` could not use it). -/
theorem fresh_map (o : Option (Cell F)) :
    store.match_3 (fun _ => Bool) (o.map (Cell.map h)) (fun _ => true) (fun _ => false) =
      store.match_3 (fun _ => Bool) o (fun _ => true) (fun _ => false) := by
  cases o with
  | none => rfl
  | some c => cases c <;> rfl

theorem same_map (o : Option (Cell F)) (e : Ty) :
    store.match_5 (fun _ => Bool) (o.map (Cell.map h)) (fun e' _ => e' == e) (fun _ => false) =
      store.match_5 (fun _ => Bool) o (fun e' _ => e' == e) (fun _ => false) := by
  cases o with
  | none => rfl
  | some c => cases c <;> rfl

theorem store_map (mem : Mem F) (tid : Nat) (t : Ty) (v p : Val F) (align : Nat) :
    store (Mem.map h mem) tid t (v.map h) (p.map h) align = Mem.map h <$> store mem tid t v p align := by
  unfold store
  dsimp only
  simp only [Val.hasTy_map, Val.hasPoison_map]
  by_cases h1 : (!v.hasTy t) = true
  · simp only [if_pos h1, Except.throw_bind', Except.map_throw']
  simp only [if_neg h1]
  by_cases h2 : v.hasPoison = true
  · simp only [if_pos h2, Except.throw_bind', Except.map_throw']
  simp only [if_neg h2]
  split
  · refine nat_bind _ (access_map h mem p _ align) ?_
    rintro ⟨r, reg, o⟩
    dsimp only
    simp only [Region.map_readonly]
    by_cases h3 : reg.readonly = true
    · simp only [if_pos h3, Except.throw_bind', Except.map_throw']
    simp only [if_neg h3]
    refine nat_bind_same fun parts => ?_
    refine nat_bind (Region.map h)
      (forIn_nat2 (fun q : (Nat × Ty) × Val F => (q.1, q.2.map h)) _ _ ?_ reg rfl ?_) ?_
    · have hz : ∀ xs : List (Val F),
          parts.zip (xs.map (Val.map h)) = (parts.zip xs).map (fun q => (q.1, q.2.map h)) := by
        intro xs; rw [List.zip_map_right]; rfl
      cases v with
      | int w a => exact hz [.int w a]
      | flt t x => exact hz [.flt t x]
      | ptr r off => exact hz [.ptr r off]
      | vec xs => simpa using hz xs
      | poison => exact hz [.poison]
    · rintro ⟨⟨d, e⟩, x⟩ reg'
      dsimp only
      split
      · rename_i sz _
        simp only [Region.map_cells, Array.getElem?_map, fresh_map, same_map]
        split
        · simp only [Except.throw_bind', Except.map_throw']
        · refine nat_bind (Region.map h) (noteWrite_map h reg' _ tid) ?_
          intro reg''
          refine nat_bind (Array.map (Cell.map h))
            (forIn_nat' _ (List.range (sz - 1)) _ (by simp) ?_) ?_
          · intro k cells
            simp [stepMap]
          · intro cells
            simp [stepMap, Region.map]
      · rfl
    · intro reg'
      simp
  · rfl

theorem gepOffset_map (L : Layout) (src : Ty) (idx : List (Ty × Val F)) :
    gepOffset L src (idx.map fun q => (q.1, q.2.map h)) = gepOffset L src idx := by
  unfold gepOffset
  dsimp only
  rw [List.forIn_map]
  congr 1
  congr 1
  funext a s
  obtain ⟨ity, v⟩ := a
  dsimp only
  simp only [Val.hasTy_map]
  split
  · rfl
  · cases v <;> rfl

theorem needFloat_map (t : FTy) (v : Val F) : needFloat t (v.map h) = h <$> needFloat t v := by
  cases v with
  | flt t' x =>
    simp only [Val.map_flt, needFloat]
    split <;> rfl
  | _ => rfl

theorem evalIBin_map (op : IBin) (fl : IntFlags) (w a b : Nat) :
    (evalIBin op fl w a b : Except String (Val G)) = Val.map h <$> evalIBin op fl w a b := by
  cases op <;> simp only [evalIBin] <;> (repeat' split) <;> rfl

theorem evalICmp_map (p : IPred) (w a b : Nat) :
    (evalICmp p w a b : Val G) = (evalICmp p w a b : Val F).map h := by
  first | rfl | simp [evalICmp]

end MemOps

/-! ## `mapM` and `foldl` -/

theorem mapM_nat {m : Type → Type} [Monad m] [LawfulMonad m] {α β γ : Type} (φ : β → γ)
    {f : α → m β} {g : α → m γ} (hfg : ∀ a, g a = φ <$> f a) :
    ∀ xs : List α, xs.mapM g = List.map φ <$> xs.mapM f
  | [] => by simp
  | a :: xs => by
    simp only [List.mapM_cons, hfg, bind_map_left, map_bind, mapM_nat φ hfg xs, map_pure, List.map_cons]

theorem foldl_nat {α β γ δ : Type} (φ : β → γ) (ψ : α → δ) {f : β → α → β} {g : γ → δ → γ}
    (hs : ∀ b a, g (φ b) (ψ a) = φ (f b a)) :
    ∀ (xs : List α) (b : β), List.foldl g (φ b) (xs.map ψ) = φ (List.foldl f b xs)
  | [], _ => rfl
  | a :: xs, b => by simp only [List.map_cons, List.foldl_cons, hs, foldl_nat φ ψ hs xs]

@[simp] theorem Thread.map_mk (h : F → G) tid blk pc regs (st : Status F) arr :
    Thread.map h { tid, blk, pc, regs, status := st, arrivals := arr } =
      { tid, blk, pc, regs := regs.map (Option.map (Val.map h)), status := st.map h, arrivals := arr } := rfl

@[simp] theorem Region.map_mk (h : F → G) space base (cells : Array (Cell F)) readonly writeonly noAddr writer
    readers :
    Region.map h { space, base, cells, readonly, writeonly, noAddr, writer, readers } =
      { space, base, cells := cells.map (Cell.map h), readonly, writeonly, noAddr, writer, readers } := rfl

@[simp] theorem Mem.map_push (h : F → G) (mem : Mem F) (reg : Region F) :
    Mem.map h (mem.push reg) = (Mem.map h mem).push (reg.map h) := by
  simp [Mem.map]

/-- The region of an `alloca` (and of a global): fresh cells hold no float. -/
theorem Region.map_fresh (h : F → G) (space base size : Nat) :
    Region.map h ({ Region.new space base (Array.replicate size .empty) with noAddr := true } : Region F) =
      { Region.new space base (Array.replicate size .empty) with noAddr := true } := by
  simp [Region.map, Region.new]

/-- The region after a lifetime marker: every cell uninitialized. -/
theorem Region.map_cleared (h : F → G) (reg : Region F) :
    Region.map h { reg with cells := reg.cells.map fun _ => .empty } =
      { reg.map h with cells := (reg.map h).cells.map fun _ => .empty } := by
  simp [Region.map, Function.comp_def]

theorem Thread.set_map (h : F → G) (th : Thread F) (d : Option Nat) (v : Val F) :
    (th.map h).set d (v.map h) = (th.set d v).map h := by
  cases d <;> simp [Thread.set, Thread.map]

/-- The lift that `do` blocks over a generic `m` use, at `m := Id` (not `Id.instMonadLiftTOfPure`,
    which instance search finds for `Id` directly). -/
abbrev liftG {ε α : Type} (x : Id α) : ExceptT ε Id α :=
  @liftM Id (ExceptT ε Id)
    (@instMonadLiftTOfMonadLift Id Id (ExceptT ε Id) ExceptT.instMonadLift (instMonadLiftT Id)) α x

@[simp] theorem liftG_eq {ε α : Type} (x : Id α) : (liftG x : ExceptT ε Id α) = pure x.run := rfl

@[simp] theorem liftE_map {α β : Type} (φ : α → β) (e : Except String α) :
    (liftE (φ <$> e) : ExceptT String Id β) = φ <$> liftE e := by
  cases e <;> rfl

theorem phiFold_map (h : F → G) (vals : List (Option Nat × Val F)) (th : Thread F) :
    (vals.map fun q => (q.1, q.2.map h)).foldl (fun th (d, v) => th.set d v) (th.map h) =
      (vals.foldl (fun th (d, v) => th.set d v) th).map h := by
  induction vals generalizing th with
  | nil => rfl
  | cons q vals ih =>
    obtain ⟨d, v⟩ := q
    simp only [List.map_cons, List.foldl_cons]
    rw [Thread.set_map, ih]

theorem mapM_needFloat_map (h : F → G) (t : FTy) (xs : List (Val F)) :
    (xs.map (Val.map h)).mapM (needFloat t) = List.map h <$> xs.mapM (needFloat t) := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.map_cons, List.mapM_cons]
    exact nat_bind h (needFloat_map h t x) fun y => nat_bind (List.map h) ih fun ys => by simp

theorem located_map {α β : Type} (φ : α → β) (tid : Nat) (loc : InstLoc) (x : ExceptT String Id α) :
    located tid loc (φ <$> x) = φ <$> located tid loc x := by
  cases x <;> rfl

/-- The map on the result of `execInst` and `runThread`. -/
def MT.map (h : F → G) (x : Mem F × Thread F) : Mem G × Thread G := (Mem.map h x.1, x.2.map h)

@[simp] theorem MT.map_mk (h : F → G) (mem : Mem F) (th : Thread F) : MT.map h (mem, th) = (Mem.map h mem, th.map h) := rfl

/-- The `next` continuation of `execInst`. -/
theorem next_map (h : F → G) (mem : Mem F) (th : Thread F) (d : Option Nat) (v : Val F) (v' : Val G)
    (hv : v' = v.map h) :
    (pure (Mem.map h mem, { (th.map h).set d v' with pc := (th.map h).pc + 1 }) : ExceptT String Id _) =
      MT.map h <$> pure (mem, { th.set d v with pc := th.pc + 1 }) := by
  subst hv
  rw [Thread.set_map]
  rfl

theorem getD_poison_map (h : F → G) (xs : List (Val F)) (k : Nat) :
    (xs.map (Val.map h))[k]?.getD .poison = (xs[k]?.getD .poison).map h := by
  rw [List.getElem?_map]
  cases xs[k]? <;> rfl

/-- The value side conditions of `next_map`. -/
macro "leafv" : tactic => `(tactic| first
  | rfl
  | exact evalICmp_map _ _ _ _ _
  | exact getD_poison_map _ _ _
  | (rw [Val.mapList_eq]; exact getD_poison_map _ _ _)
  | (simp; done)
  | ((simp only [Val.mapList_eq, List.length_map]; split <;> simp [List.map_set]); done)
  | ((split <;> simp [List.map_set]); done))

/-- The leaf goals of the `execInst` cases. -/
macro "leaf" : tactic => `(tactic| first
  | rfl
  | exact next_map _ _ _ _ _ _ (by leafv))

/-- Both sides take the same failing branch of a match whose patterns test integer literals:
    split both matches and close the mismatched pairs. -/
macro "mismatch" : tactic => `(tactic| first
  | rfl
  | ((repeat' split) <;> first | rfl | contradiction | (exfalso; simp_all)))

@[simp] theorem Val.map_eq_int_iff (h : F → G) (x : Val F) (w n : Nat) : x.map h = .int w n ↔ x = .int w n := by
  cases x <;> simp

theorem map_eq_ints (h : F → G) : ∀ (vs : List (Val F)) (ws : List (Nat × Nat)),
    vs.map (Val.map h) = ws.map (fun q => Val.int q.1 q.2) ↔ vs = ws.map (fun q => Val.int q.1 q.2)
  | [], ws => by cases ws <;> simp
  | x :: xs, [] => by simp
  | x :: xs, q :: ws => by
    simp only [List.map_cons, List.cons.injEq, Val.map_eq_int_iff, map_eq_ints h xs ws]

/-! ## Naturality of the interpreter steps -/

section Steps
variable {M : FloatModel Id F} {N : FloatModel Id G} {h : F → G} (hH : Hom M N h)
include hH


theorem zeroOf_map : ∀ t : Ty, zeroOf N t = Val.map h <$> zeroOf M t
  | .int w => by simp [zeroOf]
  | .bf16 => by simp [zeroOf, hH.lit]
  | .f32 => by simp [zeroOf, hH.lit]
  | .vec n e => by simp [zeroOf, zeroOf_map e]
  | .ptr _ | .arr .. | .struct _ => by simp [zeroOf]

theorem evalOpnd_map (c : Ctx) (regs : Array (Option (Val F))) (o : Opnd) :
    evalOpnd N c (regs.map (Option.map (Val.map h))) o = Val.map h <$> evalOpnd M c regs o := by
  cases o with
  | reg i =>
    simp only [evalOpnd, Array.getElem?_map]
    cases regs[i]? with
    | none => rfl
    | some x => cases x <;> rfl
  | glob g => simp only [evalOpnd]; split <;> rfl
  | int w v => rfl
  | flt t b => simp [evalOpnd, hH.lit]
  | zero t => exact zeroOf_map hH t
  | poison t => simp [evalOpnd]
  | undef t => simp [evalOpnd]

theorem evalCast_map (mem : Mem F) (loc : InstLoc) (op : CastOp) (src dst : Ty) (v : Val F) :
    evalCast N (Mem.map h mem) loc op src dst (v.map h) =
      Val.map h <$> evalCast M mem loc op src dst v := by
  unfold evalCast
  simp only [Val.hasTy_map]
  split
  · rfl
  · cases v with
    | poison => rfl
    | flt t x =>
      simp only [Val.map_flt]
      cases op <;> cases src <;> cases dst <;> cases t <;> first | rfl | simp [hH.ext, hH.trunc]
    | ptr r off =>
      simp only [Val.map_ptr]
      cases op <;> cases src <;> cases dst <;> try rfl
      -- bitcast: one address-space test on both sides.
      all_goals first
        | exact ite_nat (fun _ => rfl) (fun _ => rfl)
        | (simp only [Mem.getElem?_map]
           cases mem[r]? with
           | none => rfl
           | some reg =>
             simp only [Option.map_some, Region.map_noAddr, Region.map_base]
             split <;> rfl)
    | int w a =>
      simp only [Val.map_int]
      cases op <;> cases src <;> cases dst <;> (try simp only [Ty.fty]) <;> (repeat' split) <;>
        first | rfl | simp [hH.ofUInt, hH.ofSInt]
    | vec xs =>
      simp only [Val.map_vec]
      cases op <;> cases src <;> cases dst <;> rfl

theorem enterBlock_map (c : Ctx) (th : Thread F) (target : Nat) :
    enterBlock N c (th.map h) target = Thread.map h <$> enterBlock M c th target := by
  unfold enterBlock
  split
  · dsimp only
    refine nat_bind (fun vals : List (Option Nat × Val F) => vals.map fun q => (q.1, q.2.map h))
      (forIn_nat' _ _ [] rfl ?_) ?_
    · rintro ⟨d, i⟩ vals
      cases i <;> try rfl
      simp only [Thread.map_blk]
      split
      · refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs _) fun v => ?_
        simp only [Val.hasTy_map]
        split
        · rfl
        · simp [stepMap]
      · rfl
    · intro vals
      simp only [map_pure]
      rw [phiFold_map]
      rfl
  · rfl

/-- The statement of `execInst_map`, per instruction. -/
abbrev ExecNat (M : FloatModel Id F) (N : FloatModel Id G) (h : F → G) (i : Inst) : Prop :=
  ∀ (c : Ctx) (mem : Mem F) (th : Thread F) (d : Option Nat),
    execInst N c (Mem.map h mem) (th.map h) d i = MT.map h <$> execInst M c mem th d i

theorem execInst_ibin_map op fl w a b : ExecNat M N h (.ibin op fl w a b) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs a) fun x => ?_
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs b) fun y => ?_
  cases op <;> cases x <;> cases y <;>
    simp only [Val.map_flt, Val.map_int, Val.map_ptr, Val.map_vec, Val.map_poison] <;>
    (repeat' split) <;> (try simp only [evalIBin_map h, liftE_map, bind_map_left]) <;>
    first | leaf | (refine nat_bind_same fun r => ?_; leaf)

theorem execInst_icmp_map p t a b : ExecNat M N h (.icmp p t a b) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs a) fun x => ?_
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs b) fun y => ?_
  cases t <;> cases x <;> cases y <;>
    simp only [Val.map_flt, Val.map_int, Val.map_ptr, Val.map_vec, Val.map_poison] <;>
    (repeat' split) <;> leaf

theorem execInst_fbin_map op t a b : ExecNat M N h (.fbin op t a b) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs a) fun x => ?_
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs b) fun y => ?_
  cases x <;> cases y <;>
    simp only [Val.map_flt, Val.map_int, Val.map_ptr, Val.map_vec, Val.map_poison] <;>
    (repeat' split) <;> (try simp only [liftG_eq, pure_bind, map_pure, Thread.map_blk, Thread.map_pc, hH.bin]) <;>
    leaf

theorem execInst_fneg_map t a : ExecNat M N h (.fneg t a) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs a) fun x => ?_
  cases x <;>
    simp only [Val.map_flt, Val.map_int, Val.map_ptr, Val.map_vec, Val.map_poison] <;>
    (repeat' split) <;> (try simp only [liftG_eq, pure_bind, map_pure, Thread.map_blk, Thread.map_pc, hH.neg]) <;>
    leaf

theorem execInst_cast_map op src dst a : ExecNat M N h (.cast op src dst a) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs a) fun x => ?_
  refine nat_bind (Val.map h) (evalCast_map hH mem _ op src dst x) fun r => ?_
  leaf

theorem execInst_select_map t cnd a b : ExecNat M N h (.select t cnd a b) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs a) fun x => ?_
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs b) fun y => ?_
  simp only [Val.hasTy_map]
  split
  · rfl
  · refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs cnd) fun z => ?_
    cases z with
    | int w k => rcases w with _ | _ | w <;> rcases k with _ | _ | k <;> leaf
    | _ => leaf

theorem execInst_load_map t p al : ExecNat M N h (.load t p al) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs p) fun x => ?_
  simp only [Thread.map_tid, load_map h, liftE_map, bind_map_left]
  refine nat_bind_same fun r => ?_
  obtain ⟨mem', v⟩ := r
  exact next_map h mem' th d v _ rfl

theorem execInst_store_map t v p al : ExecNat M N h (.store t v p al) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs v) fun x => ?_
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs p) fun y => ?_
  simp only [Thread.map_tid, store_map h, liftE_map, bind_map_left]
  refine nat_bind_same fun mem' => ?_
  rfl

omit hH in
theorem size_map (mem : Mem F) (r : Nat) :
    ((Mem.map h mem)[r]?.map fun x => (x.cells.size : Int)) = mem[r]?.map fun x => (x.cells.size : Int) := by
  rw [Mem.getElem?_map]
  cases mem[r]? <;> simp

theorem execInst_gep_map inb src base idx : ExecNat M N h (.gep inb src base idx) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (List.map fun q : Ty × Val F => (q.1, q.2.map h)) (mapM_nat _ ?_ idx) fun idxv => ?_
  · rintro ⟨t, o⟩
    dsimp only
    refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs o) fun v => ?_
    rfl
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs base) fun bv => ?_
  cases bv <;> try leaf
  simp only [Val.map_ptr, gepOffset_map h]
  refine nat_bind_same fun od => ?_
  cases od with
  | none => leaf
  | some delta =>
    simp only [size_map]
    split <;> leaf

theorem execInst_extract_map vt v ix : ExecNat M N h (.extract vt v ix) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs v) fun x => ?_
  simp only [Val.hasTy_map]
  split
  · rfl
  · refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs ix) fun y => ?_
    cases x <;> cases y <;> leaf

theorem execInst_insert_map vt v e ix : ExecNat M N h (.insert vt v e ix) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs v) fun x => ?_
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs e) fun y => ?_
  simp only [Val.hasTy_map]
  split
  · rfl
  · refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs ix) fun z => ?_
    cases x <;> cases z <;> leaf

theorem call1 loc p (y : F) : (N.call loc p [h y]).run = h (M.call loc p [y]).run := hH.call loc p [y]

/-! One lemma per primitive: each case splits its own argument patterns. -/

theorem execInst_rsqrt_map t args : ExecNat M N h (.call (.rsqrt t) args) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (List.map (Val.map h)) (mapM_nat _ (evalOpnd_map hH c th.regs) args) fun vs => ?_
  rcases vs with _ | ⟨x, _ | ⟨y, vs⟩⟩
  · rfl
  · simp only [List.map_cons, List.map_nil, needFloat_map h, liftE_map, bind_map_left]
    refine nat_bind_same fun y => ?_
    simp only [liftG_eq, pure_bind, call1 hH]
    leaf
  · rfl

theorem execInst_fmuladd_map t args : ExecNat M N h (.call (.fmuladd t) args) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (List.map (Val.map h)) (mapM_nat _ (evalOpnd_map hH c th.regs) args) fun vs => ?_
  rcases vs with _ | ⟨x, _ | ⟨y, _ | ⟨z, _ | ⟨u, vs⟩⟩⟩⟩
  · rfl
  · rfl
  · rfl
  · simp only [List.map_cons, List.map_nil]
    rw [show [x.map h, y.map h, z.map h].mapM (needFloat t) = List.map h <$> [x, y, z].mapM (needFloat t)
      from mapM_needFloat_map h t [x, y, z]]
    simp only [liftE_map, bind_map_left]
    refine nat_bind_same fun xs => ?_
    simp only [liftG_eq, pure_bind, hH.call]
    leaf
  · rfl

set_option maxHeartbeats 2000000 in
theorem execInst_convert_map args : ExecNat M N h (.call .convertF32U32 args) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (List.map (Val.map h)) (mapM_nat _ (evalOpnd_map hH c th.regs) args) fun vs => ?_
  rcases vs with _ | ⟨x, _ | ⟨y, vs⟩⟩
  · rfl
  · cases x with
    | int w n =>
      simp only [List.map_cons, List.map_nil, Val.map_int]
      by_cases hw : w = 32
      · subst hw
        simp only [liftG_eq, pure_bind, Thread.map_blk, Thread.map_pc, hH.ofUInt]
        leaf
      · mismatch
    | poison => simp only [List.map_cons, List.map_nil, Val.map_poison]; leaf
    | _ => rfl
  · cases x with
    | int w n => simp only [List.map_cons, Val.map_int]; mismatch
    | _ => rfl

set_option maxHeartbeats 2000000 in
theorem execInst_lifetime_map (p : Prim) (hp : p = .lifetimeStart ∨ p = .lifetimeEnd) args :
    ExecNat M N h (.call p args) := by
  intro c mem th d
  rcases hp with rfl | rfl
  all_goals
    unfold execInst; dsimp only
    refine nat_bind (List.map (Val.map h)) (mapM_nat _ (evalOpnd_map hH c th.regs) args) fun vs => ?_
    rcases vs with _ | ⟨x, _ | ⟨y, _ | ⟨z, vs⟩⟩⟩
    · rfl
    · cases x with
      | int w k => simp only [List.map_cons, List.map_nil, Val.map_int]; mismatch
      | _ => rfl
    · cases x with
      | int w k =>
        cases y with
        | ptr r off =>
          simp only [List.map_cons, List.map_nil, Val.map_int, Val.map_ptr]
          by_cases hw : w = 64
          · subst hw
            by_cases ho : off = 0
            · subst ho
              try dsimp only
              simp only [Mem.getElem?_map]
              cases mem[r]? with
              | none => rfl
              | some reg =>
                simp only [Option.map_some, Region.map_space]
                split
                · rfl
                · rw [map_pure]
                  apply congrArg pure
                  show (_, _) = (Mem.map h _, Thread.map h _)
                  refine Prod.ext ?_ ?_
                  · show Array.set! _ _ _ = Mem.map h (Array.set! _ _ _)
                    simp [Mem.map, Array.set!, Array.map_setIfInBounds, Region.map, Function.comp_def]
                  · rfl
            · mismatch
          · mismatch
        | _ => first | rfl | (simp only [List.map_cons, List.map_nil, Val.map_int]; mismatch)
      | _ => rfl
    · cases x with
      | int w k => first | rfl | (simp only [List.map_cons, Val.map_int]; mismatch)
      | _ => rfl

set_option maxHeartbeats 1000000 in
theorem execInst_barrier_map args : ExecNat M N h (.call .wgBarrier args) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (List.map (Val.map h)) (mapM_nat _ (evalOpnd_map hH c th.regs) args) fun vs => ?_
  simp only [Thread.map_arrivals, Thread.map_blk, Thread.map_pc]
  split
  · rfl
  · by_cases hv : vs = [.int 32 2, .int 32 5, .int 32 1]
    · subst hv; rfl
    · have hv' : vs.map (Val.map h) ≠ [.int 32 2, .int 32 5, .int 32 1] := fun e =>
        hv ((map_eq_ints h vs [(32, 2), (32, 5), (32, 1)]).1 e)
      mismatch

theorem execInst_simdSum_map t args : ExecNat M N h (.call (.simdSum t) args) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (List.map (Val.map h)) (mapM_nat _ (evalOpnd_map hH c th.regs) args) fun vs => ?_
  rcases vs with _ | ⟨x, _ | ⟨y, vs⟩⟩
  · rfl
  · simp only [List.map_cons, List.map_nil, Thread.map_arrivals, Thread.map_blk, Thread.map_pc]
    split <;> rfl
  · rfl

theorem execInst_simdBroadcast_map t args : ExecNat M N h (.call (.simdBroadcast t) args) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (List.map (Val.map h)) (mapM_nat _ (evalOpnd_map hH c th.regs) args) fun vs => ?_
  rcases vs with _ | ⟨x, _ | ⟨y, _ | ⟨z, vs⟩⟩⟩
  · rfl
  · rfl
  · simp only [List.map_cons, List.map_nil, Thread.map_arrivals, Thread.map_blk, Thread.map_pc]
    split <;> rfl
  · rfl

theorem execInst_call_map p args : ExecNat M N h (.call p args) := by
  cases p with
  | rsqrt t => exact execInst_rsqrt_map hH t args
  | fmuladd t => exact execInst_fmuladd_map hH t args
  | convertF32U32 => exact execInst_convert_map hH args
  | lifetimeStart => exact execInst_lifetime_map hH _ (.inl rfl) args
  | lifetimeEnd => exact execInst_lifetime_map hH _ (.inr rfl) args
  | wgBarrier => exact execInst_barrier_map hH args
  | simdSum t => exact execInst_simdSum_map hH t args
  | simdBroadcast t => exact execInst_simdBroadcast_map hH t args

theorem execInst_freeze_map t a : ExecNat M N h (.freeze t a) := by
  intro c mem th d
  unfold execInst; dsimp only
  refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs a) fun x => ?_
  simp only [Val.hasTy_map, Val.hasPoison_map]
  split
  · rfl
  · split
    · rfl
    · leaf

omit hH in
theorem execInst_alloca_map t al : ExecNat M N h (.alloca t al) := by
  intro c mem th d
  unfold execInst; dsimp only
  split
  all_goals first
    | rfl
    | (split
       · rfl
       · rw [map_pure]
         apply congrArg pure
         show (_, _) = (Mem.map h _, Thread.map h _)
         refine Prod.ext ?_ ?_
         · show Array.push _ _ = Mem.map h (Array.push _ _)
           first
             | (rw [Mem.map_push, Region.map_fresh]; done)
             | (simp [Mem.map, Region.map, Region.new]; done)
         · show _ = Thread.map h _
           rw [Mem.size_map, show (Val.ptr mem.size 0 : Val G) = (Val.ptr mem.size 0 : Val F).map h from rfl,
             Thread.set_map]
           rfl)

theorem execInst_map (c : Ctx) (mem : Mem F) (th : Thread F) (d : Option Nat) (i : Inst) :
    execInst N c (Mem.map h mem) (th.map h) d i = MT.map h <$> execInst M c mem th d i := by
  cases i with
  | ibin op fl w a b => exact execInst_ibin_map hH op fl w a b c mem th d
  | icmp p t a b => exact execInst_icmp_map hH p t a b c mem th d
  | fbin op t a b => exact execInst_fbin_map hH op t a b c mem th d
  | fneg t a => exact execInst_fneg_map hH t a c mem th d
  | cast op src dst a => exact execInst_cast_map hH op src dst a c mem th d
  | select t cnd a b => exact execInst_select_map hH t cnd a b c mem th d
  | phi t inc => rfl
  | load t p al => exact execInst_load_map hH t p al c mem th d
  | store t v p al => exact execInst_store_map hH t v p al c mem th d
  | gep inb src base idx => exact execInst_gep_map hH inb src base idx c mem th d
  | extract vt v ix => exact execInst_extract_map hH vt v ix c mem th d
  | insert vt v e ix => exact execInst_insert_map hH vt v e ix c mem th d
  | call p args => exact execInst_call_map hH p args c mem th d
  | freeze t a => exact execInst_freeze_map hH t a c mem th d
  | alloca t al => exact execInst_alloca_map t al c mem th d

theorem execTerm_map (c : Ctx) (th : Thread F) (t : Term) :
    execTerm N c (th.map h) t = Thread.map h <$> execTerm M c th t := by
  cases t with
  | br b => exact enterBlock_map hH c th b
  | condbr cnd t f =>
    simp only [execTerm]
    refine nat_bind (Val.map h) (evalOpnd_map hH c th.regs cnd) fun v => ?_
    cases v with
    | int w k =>
      rcases w with _ | _ | w <;> rcases k with _ | _ | k <;>
        first | rfl | exact enterBlock_map hH c th _
    | _ => rfl
  | retVoid => rfl
  | unreachable => rfl

theorem runThread_map (c : Ctx) : ∀ (fuel : Nat) (mem : Mem F) (th : Thread F),
    runThread N c fuel (Mem.map h mem) (th.map h) = MT.map h <$> runThread M c fuel mem th
  | 0, mem, th => rfl
  | fuel + 1, mem, th => by
    simp only [runThread, Thread.map_status]
    cases hs : th.status with
    | run =>
      simp only [Status.map_run, Thread.map_blk, Thread.map_pc, Thread.map_tid]
      split
      · split
        · rw [execInst_map hH, located_map, bind_map_left]
          refine nat_bind_same fun r => ?_
          obtain ⟨mem', th'⟩ := r
          exact runThread_map c fuel mem' th'
        · rw [execTerm_map hH, located_map, bind_map_left]
          refine nat_bind_same fun th' => ?_
          exact runThread_map c fuel mem th'
      · rfl
    | _ => rfl

end Steps

/-- Stated over a generic monad so that `simp` finds it at the instance path the interpreter's
    `do` blocks use. -/
theorem throwG_bind {m : Type → Type} [Monad m] [LawfulMonad m] {ε α β : Type} (e : ε)
    (k : α → ExceptT ε m β) : (throw e : ExceptT ε m α) >>= k = throw e := by
  apply ExceptT.ext
  simp

/-- Closes leaf goals (`throw` on both sides, or `pure` of mapped values) without unfolding the
    array maps, which are well-founded and expensive to unfold. -/
macro "tclose" : tactic => `(tactic| first
  | (simp only [throwG_bind, ExceptT.map_throw]; done)
  | (simp only [throwG_bind, ExceptT.map_throw, map_pure, stepMap]; done)
  | rfl)

theorem match1_nat {β γ : Type} {s : Status F} {a : Option Nat → Prim → List (Val F) → β} {b : Status F → β}
    {a' : Option Nat → Prim → List (Val F) → γ} {b' : Status F → γ} {ψ : γ → β}
    (ha : ∀ d p args, a d p args = ψ (a' d p args)) (hb : ∀ x, b x = ψ (b' x)) :
    resolveSimd.match_1 (fun _ => β) s a b = ψ (resolveSimd.match_1 (fun _ => γ) s a' b') := by
  cases s with
  | coll d p args => exact ha d p args
  | _ => exact hb _

theorem match7_nat {β γ : Type} {s : Status F} {a : Option Nat → Prim → Val F → List (Val F) → β}
    {b : Status F → β} {a' : Option Nat → Prim → Val F → List (Val F) → γ} {b' : Status F → γ} {ψ : γ → β}
    (ha : ∀ d p x tl, a d p x tl = ψ (a' d p x tl)) (hb : ∀ x, b x = ψ (b' x)) :
    resolveSimd.match_7 (fun _ => β) s a b = ψ (resolveSimd.match_7 (fun _ => γ) s a' b') := by
  cases s with
  | coll d p args =>
    cases args with
    | nil => exact hb _
    | cons x tl => exact ha d p x tl
  | _ => exact hb _

theorem match4_nat {β γ : Type} {p : Prim} {a1 a2 : FTy → β} {a3 : Prim → β} {b1 b2 : FTy → γ}
    {b3 : Prim → γ} {ψ : γ → β} (h1 : ∀ t, a1 t = ψ (b1 t)) (h2 : ∀ t, a2 t = ψ (b2 t))
    (h3 : ∀ x, a3 x = ψ (b3 x)) :
    resolveSimd.match_4 (fun _ => β) p a1 a2 a3 = ψ (resolveSimd.match_4 (fun _ => γ) p b1 b2 b3) := by
  cases p with
  | simdSum t => exact h1 t
  | simdBroadcast t => exact h2 t
  | _ => exact h3 _

theorem match13_nat {β γ : Type} {o : Option (Option Nat)} {a : Nat → β} {b : Option (Option Nat) → β}
    {a' : Nat → γ} {b' : Option (Option Nat) → γ} {ψ : γ → β}
    (ha : ∀ k, a k = ψ (a' k)) (hb : ∀ x, b x = ψ (b' x)) :
    resolveSimd.match_13 (fun _ => β) o a b = ψ (resolveSimd.match_13 (fun _ => γ) o a' b') := by
  rcases o with _ | _ | k
  · exact hb _
  · exact hb _
  · exact ha k

/-- The map on the result of `resolveBarrier`. -/
def MA.map (h : F → G) (x : Mem F × Array (Thread F)) : Mem G × Array (Thread G) :=
  (Mem.map h x.1, x.2.map (Thread.map h))

theorem nat_bind_eq {m : Type → Type} [Monad m] [LawfulMonad m] {α γ δ : Type} {ψ : γ → δ}
    {x y : m α} {k : α → m γ} {k' : α → m δ}
    (hxy : y = x) (hk : ∀ a, k' a = ψ <$> k a) : y >>= k' = ψ <$> (x >>= k) := by
  subst hxy; exact nat_bind_same hk

theorem forIn_nat_arr {m : Type → Type} [Monad m] [LawfulMonad m] {α α' β γ : Type} (ψ : α → α')
    (φ : β → γ) {f : α → β → m (ForInStep β)} {g : α' → γ → m (ForInStep γ)}
    (xs : Array α) (b : β) {c : γ} (hc : c = φ b) (hfg : ∀ a s, g (ψ a) (φ s) = stepMap φ <$> f a s) :
    forIn (xs.map ψ) c g = φ <$> forIn xs b f := by
  subst hc
  rw [Array.forIn_map, ← Array.forIn_toList, ← Array.forIn_toList]
  exact forIn_nat φ hfg _ b

theorem resolveBarrier_map (h : F → G) (mem : Mem F) (ths : Array (Thread F)) :
    resolveBarrier (m := Id) (Mem.map h mem) (ths.map (Thread.map h)) =
      MA.map h <$> resolveBarrier (m := Id) mem ths := by
  unfold resolveBarrier
  simp only [Array.getElem?_map]
  cases ths[0]? with
  | none => rfl
  | some t0 =>
    simp only [Option.map_some, Thread.map_status]
    cases hs : t0.status with
    | bar flags =>
      simp only [Status.map_bar]
      refine nat_bind_eq ?_ fun _ => ?_
      · rw [Array.forIn_map]
        congr 1; funext th u
        simp only [Thread.map_status, Thread.map_loc, Thread.map_tid]
        cases th.status <;> rfl
      · simp only [map_pure, MA.map]
        congr 2
        · simp only [Mem.map, Array.map_map]
          congr 1; funext r
          simp only [Function.comp_def, Region.map_space]
          split <;> simp [Region.map]
        · simp only [Array.map_map]
          rfl
    | _ => rfl

theorem Thread.map_default (h : F → G) : Thread.map h (default : Thread F) = default := by
  have hr : (default : Thread F).regs = #[] := rfl
  have hs : (default : Thread F).status = .run := rfl
  unfold Thread.map
  rw [hr, hs]
  simp only [Array.map_empty, Status.map_run]
  rfl

theorem forIn_nat_arr' {m : Type → Type} [Monad m] [LawfulMonad m] {α β γ : Type}
    (φ : β → γ) {f : α → β → m (ForInStep β)} {g : α → γ → m (ForInStep γ)}
    (xs : Array α) (b : β) {c : γ} (hc : c = φ b) (hfg : ∀ a s, g a (φ s) = stepMap φ <$> f a s) :
    forIn xs c g = φ <$> forIn xs b f := by
  subst hc
  rw [← Array.forIn_toList, ← Array.forIn_toList]
  exact forIn_nat φ hfg _ b

/-! Sem's own matchers in `resolveSimd`, on a mapped status. -/

theorem match1_map {β : Type} (h : F → G) (s : Status F) (a : Option Nat → Prim → List (Val G) → β)
    (b : Status G → β) :
    resolveSimd.match_1 (fun _ => β) (s.map h) a b =
      resolveSimd.match_1 (fun _ => β) s (fun d p args => a d p (args.map (Val.map h))) (fun x => b (x.map h)) := by
  cases s <;> rfl

theorem match7_map {β : Type} (h : F → G) (s : Status F) (a : Option Nat → Prim → Val G → List (Val G) → β)
    (b : Status G → β) :
    resolveSimd.match_7 (fun _ => β) (s.map h) a b =
      resolveSimd.match_7 (fun _ => β) s (fun d p x tl => a d p (x.map h) (tl.map (Val.map h)))
        (fun x => b (x.map h)) := by
  cases s with
  | coll d p args => cases args <;> rfl
  | _ => rfl

theorem match11_map {β : Type} (h : F → G) (s : Status F) (a : Option Nat → Prim → Val G → Nat → β)
    (b : Status G → β) :
    resolveSimd.match_11 (fun _ => β) (s.map h) a b =
      resolveSimd.match_11 (fun _ => β) s (fun d p x k => a d p (x.map h) k) (fun x => b (x.map h)) := by
  cases s with
  | coll d p args =>
    rcases args with _ | ⟨x, _ | ⟨y, rest⟩⟩
    · rfl
    · rfl
    · cases y with
      | int w k =>
        -- The pattern tests `w = 16`, which reduces only on a numeral or on `w + 17`.
        rcases w with _|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|w <;>
          first | rfl | (rcases rest with _ | ⟨u, rest⟩ <;> rfl)
      | _ => first | rfl | (cases rest <;> rfl)
  | _ => rfl

theorem match9_nat {β γ : Type} (h : F → G) {R : Except String (List (Option F))}
    {R' : Except String (List (Option G))} {aG : List (Option G) → β} {bG : String → β}
    {aF : List (Option F) → γ} {bF : String → γ} {ψ : γ → β}
    (hR : R' = List.map (Option.map h) <$> R) (ha : ∀ v, aG (v.map (Option.map h)) = ψ (aF v))
    (hb : ∀ e, bG e = ψ (bF e)) :
    resolveSimd.match_9 (fun _ => β) R' aG bG = ψ (resolveSimd.match_9 (fun _ => γ) R aF bF) := by
  subst hR
  cases R with
  | error e => exact hb e
  | ok v => exact ha v

theorem join_isNone_map (h : F → G) (v : List (Option F)) (k : Nat) :
    ((v.map (Option.map h))[k]?.join).isNone = (v[k]?.join).isNone := by
  rw [List.getElem?_map]
  cases v[k]? with
  | none => rfl
  | some o => cases o <;> rfl

/-- The update of a waiting lane in `resolveSimd`. -/
theorem upd_leaf (h : F → G) (s : Array (Thread F)) (t : Nat) (d : Option Nat) (res : Val F) (res' : Val G)
    (hr : res' = res.map h) :
    (pure (ForInStep.yield ((s.map (Thread.map h)).set! t
        { ((s[t]!).map h).set d res' with status := .run, pc := ((s[t]!).map h).pc + 1 })) :
        ExceptT Err Id (ForInStep (Array (Thread G)))) =
      stepMap (Array.map (Thread.map h)) <$>
        pure (ForInStep.yield (s.set! t { (s[t]!).set d res with status := .run, pc := (s[t]!).pc + 1 })) := by
  subst hr
  rw [Thread.set_map]
  simp only [map_pure, stepMap, Array.set!, Array.map_setIfInBounds]
  rfl

theorem getElem!_map_thread (h : F → G) (ths : Array (Thread F)) (t : Nat) :
    (ths.map (Thread.map h))[t]! = (ths[t]!).map h := by
  simp only [getElem!_def, Array.getElem?_map]
  cases ths[t]? with
  | none => exact (Thread.map_default h).symm
  | some th => rfl

section Group
variable {M : FloatModel Id F} {N : FloatModel Id G} {h : F → G} (hH : Hom M N h)
include hH

/-- The update loop of `resolveSimd`, after its result value is mapped. -/
macro "updLoop" : tactic => `(tactic|
  (refine nat_bind (Array.map (Thread.map _)) (forIn_nat' _ _ _ rfl ?_) fun s' => by tclose
   intro t s''
   simp only [getElem!_map_thread, Thread.map_status, match1_map]
   refine match1_nat (ψ := Functor.map _) (fun d p args => ?_) (fun _ => by tclose)
   exact upd_leaf _ _ _ _ _ _ rfl))

set_option maxHeartbeats 4000000 in
theorem resolveSimd_map (ths : Array (Thread F)) : resolveSimd N (ths.map (Thread.map h)) =
    Option.map (Array.map (Thread.map h)) <$> resolveSimd M ths := by
  unfold resolveSimd
  dsimp only
  simp (config := { maxSteps := 10000000 }) only [Array.size_map, getElem!_map_thread, Thread.map_status, Thread.map_loc, Thread.map_tid,
    Status.isDone_map, match1_map, match7_map, match11_map]
  refine nat_bind (fun s : Array (Thread F) × Bool => (s.1.map (Thread.map h), s.2))
    (forIn_nat' _ _ (ths, false) rfl ?_) ?_
  · rintro g ⟨out, prog⟩
    dsimp only
    refine ite_nat (ψ := Functor.map _) (fun _ => by tclose) fun _ => ?_
    refine ite_nat (ψ := Functor.map _) (fun _ => by tclose) fun _ => ?_
    refine match1_nat (ψ := Functor.map _) (fun d p args => ?_) (fun _ => by tclose)
    refine nat_bind_eq rfl fun _ => ?_
    refine match9_nat h (ψ := Functor.map _) ?_ ?_ (fun _ => by tclose)
    · refine mapM_nat (Option.map h) (fun k => ?_) _
      refine ite_nat (ψ := Functor.map _) (fun _ => ?_) (fun _ => by tclose)
      refine match7_nat (ψ := Functor.map _) (fun d' p' x tl => ?_) (fun _ => by tclose)
      refine match4_nat (ψ := Functor.map _) (fun t => ?_) (fun t => ?_) (fun _ => by tclose)
      · rw [needFloat_map h]; cases needFloat _ _ <;> rfl
      · rw [needFloat_map h]; cases needFloat _ _ <;> rfl
    · intro v
      simp only [pure_bind]
      refine match4_nat (ψ := Functor.map _) (fun t => ?_) (fun t => ?_) (fun _ => by tclose)
      · simp only [liftG_eq, pure_bind, hH.simdSum]
        updLoop
      · refine match13_nat (ψ := Functor.map _) (fun k => ?_) (fun _ => by tclose)
        refine ite_nat (ψ := Functor.map _) (fun _ => by tclose) fun _ => ?_
        simp only [join_isNone_map]
        refine ite_nat (ψ := Functor.map _) (fun _ => by tclose) fun _ => ?_
        simp only [liftG_eq, pure_bind, hH.simdBroadcast]
        updLoop
  · rintro ⟨out, prog⟩
    cases prog <;> rfl

theorem runGroup_map (c : Ctx) (fuel : Nat) : ∀ (rounds : Nat) (mem : Mem F) (ths : Array (Thread F)),
    runGroup N c fuel rounds (Mem.map h mem) (ths.map (Thread.map h)) =
      Mem.map h <$> runGroup M c fuel rounds mem ths
  | 0, _, _ => rfl
  | rounds + 1, mem, ths => by
    simp only [runGroup]
    refine nat_bind (fun s : Mem F × Array (Thread F) => (Mem.map h s.1, s.2.map (Thread.map h)))
      (forIn_nat_arr (Thread.map h) _ ths (mem, #[]) (by simp) ?_) ?_
    · rintro th ⟨mem', out⟩
      dsimp only
      rw [runThread_map hH, bind_map_left]
      refine nat_bind_same fun r => ?_
      obtain ⟨m', t⟩ := r
      simp [stepMap]
    · rintro ⟨mem', out⟩
      dsimp only
      simp only [Array.all_map, Function.comp_def, Thread.map_status, Status.isDone_map]
      split
      · rfl
      · rw [resolveSimd_map hH, bind_map_left]
        refine nat_bind_same fun r => ?_
        cases r with
        | some ths' => exact runGroup_map c fuel rounds mem' ths'
        | none =>
          dsimp only
          rw [resolveBarrier_map, bind_map_left]
          refine nat_bind_same fun r => ?_
          obtain ⟨m'', ths''⟩ := r
          exact runGroup_map c fuel rounds m'' ths''

/-- The yield at the end of one parameter binding. -/
macro "bindLeaf" : tactic => `(tactic| first
  | tclose
  | (simp [stepMap, Mem.map, Array.set!]; done)
  | (simp [stepMap, Mem.map, Region.map, Array.set!, Array.map_setIfInBounds]; done))

theorem run_map (f : Func) (l : Launch F) (fuel rounds : Nat) :
    run N f (l.map h) fuel rounds = Mem.map h <$> run M f l fuel rounds := by
  unfold run
  dsimp only
  by_cases hc : (f.params.size != f.binds.size) = true
  · rw [if_pos hc, if_pos hc]
    tclose
  · rw [if_neg hc, if_neg hc]
    -- The binding loop's state is (regions, slots used).
    refine nat_bind (fun s : Mem F × List Nat => (Mem.map h s.1, s.2))
      (forIn_nat' _ _ (l.regions, []) rfl ?_) fun s => ?_
    · rintro ⟨p, b⟩ ⟨regs, used⟩
      dsimp only
      cases b with
      | buffer slot space access =>
        cases hp : p.ty with
        | ptr sp =>
          simp only [Mem.getElem?_map]
          cases regs[slot]? with
          | none => tclose
          | some reg =>
            simp only [Option.map_some, Region.map_space, Region.map_base, Region.map_cells, Array.size_map,
              Region.map_readonly, Region.map_writeonly, Region.map_noAddr]
            -- One check at a time (`split` runs out of simp steps on this body).
            by_cases c1 : used.contains slot = true
            · rw [if_pos c1, if_pos c1]; tclose
            rw [if_neg c1, if_neg c1]
            by_cases c2 : (space != sp || reg.space != sp) = true
            · rw [if_pos c2, if_pos c2]; tclose
            rw [if_neg c2, if_neg c2]
            by_cases c3 : (access == Access.write) = true
            · rw [if_pos c3, if_pos c3]; tclose
            rw [if_neg c3, if_neg c3]
            cases p.align with
            | some al =>
              try dsimp only
              by_cases c4 : (reg.base % al != 0) = true
              · rw [if_pos c4, if_pos c4]; tclose
              rw [if_neg c4, if_neg c4]
              cases p.deref with
              | some n =>
                try dsimp only
                by_cases c5 : reg.cells.size < n
                · rw [if_pos c5, if_pos c5]; tclose
                rw [if_neg c5, if_neg c5]
                bindLeaf
              | none =>
                try dsimp only
                bindLeaf
            | none =>
              try dsimp only
              cases p.deref with
              | some n =>
                try dsimp only
                by_cases c5 : reg.cells.size < n
                · rw [if_pos c5, if_pos c5]; tclose
                rw [if_neg c5, if_neg c5]
                bindLeaf
              | none =>
                try dsimp only
                bindLeaf
        | _ => tclose
      | _ =>
        cases hp : p.ty with
        | int w =>
          -- The pattern tests `w = 32`, which reduces only on a numeral or on `w + 33`.
          rcases w with _|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|_|w <;> tclose
        | _ => tclose
    obtain ⟨regs, used⟩ := s
    try dsimp only
    · refine nat_bind (Mem.map h) (forIn_nat_arr' (Mem.map h) f.globals regs rfl ?_) fun regs' => ?_
      · intro g s
        (repeat' split) <;> first | tclose | (simp [stepMap, Mem.map, Region.map, Region.new]; done)
      · rw [← runGroup_map hH]
        simp only [Mem.size_map]
        congr 1
        simp only [Array.map_map, Launch.map_lsize]
        congr 1
        funext tid
        simp only [Function.comp_def, Thread.map_mk, Status.map_run, Array.map_map]
        congr 2
        funext i
        cases f.binds[i]? with
        | none => rfl
        | some a => cases a <;> rfl

/-- The naturality theorem: running on a launch whose floats are mapped by a homomorphism gives the
    mapped result, errors included. -/
theorem run_nat (f : Func) (l : Launch F) (fuel rounds : Nat) :
    (run N f (l.map h) fuel rounds).run = ((run M f l fuel rounds).run).map (Mem.map h) := by
  rw [run_map hH]
  generalize run M f l fuel rounds = x
  cases x <;> rfl

end Group

/-! ## Evaluating terms in a value model -/

/-- Rebuilds the 32 lanes of a simdgroup collective from its mask and the active lanes' values. -/
def rebuild {α : Type} : List Bool → List α → List (Option α)
  | [], _ => []
  | true :: bs, x :: xs => some x :: rebuild bs xs
  | true :: bs, [] => none :: rebuild bs []
  | false :: bs, xs => none :: rebuild bs xs

theorem rebuild_map {α β : Type} (g : α → β) : ∀ lanes : List (Option α),
    rebuild (lanes.map Option.isSome) ((lanes.filterMap id).map g) = lanes.map (Option.map g)
  | [] => rfl
  | none :: lanes => by simp [rebuild, rebuild_map g lanes]
  | some a :: lanes => by simp [rebuild, rebuild_map g lanes]

/-- The operation of a head on the values of its arguments. Ill-formed nodes (wrong arity), which
    no run of `Free` builds, evaluate to `V.lit .f32 0`. -/
def evalHead (V : ValueModel F) (ι : Nat → Nat → F) : Head → List F → F
  | .input b i, _ => ι b i
  | .lit t b, _ => V.lit t b
  | .bin op t, [a, b] => V.bin op t a b
  | .neg t, [a] => V.neg t a
  | .ext s d, [a] => V.ext s d a
  | .trunc s d, [a] => V.trunc s d a
  | .ofUInt t w n, _ => V.ofUInt t w n
  | .ofSInt t w n, _ => V.ofSInt t w n
  | .call p, xs => V.call p xs
  | .simdSum t act, xs => V.simdSum t (rebuild act xs)
  | .simdBroadcast t k act, xs => V.simdBroadcast t (rebuild act xs) k
  | _, _ => V.lit .f32 0

mutual
/-- The value of a term in `V`, with input `buf`, element `idx` given by `ι buf idx`. -/
def eval (V : ValueModel F) (ι : Nat → Nat → F) : FT → F
  | .node hd args => evalHead V ι hd (evalList V ι args)

def evalList (V : ValueModel F) (ι : Nat → Nat → F) : List FT → List F
  | [] => []
  | x :: xs => eval V ι x :: evalList V ι xs
end

theorem evalList_eq (V : ValueModel F) (ι : Nat → Nat → F) : ∀ xs, evalList V ι xs = xs.map (eval V ι)
  | [] => by simp [evalList]
  | x :: xs => by simp [evalList, evalList_eq V ι xs]

theorem eval_node (V : ValueModel F) (ι : Nat → Nat → F) (hd : Head) (args : List FT) :
    eval V ι (.node hd args) = evalHead V ι hd (args.map (eval V ι)) := by
  rw [eval, evalList_eq]

/-- `eval V ι` is a homomorphism from the free model to `V`. -/
theorem eval_hom (V : ValueModel F) (ι : Nat → Nat → F) : Hom Free V.toModel (eval V ι) where
  lit t b := by
    show V.lit t b = eval V ι (.node (.lit t b) [])
    rw [eval_node]; rfl
  bin _ op t x y := by
    show V.bin op t (eval V ι x) (eval V ι y) = eval V ι (.node (.bin op t) [x, y])
    rw [eval_node]; rfl
  neg _ t x := by
    show V.neg t (eval V ι x) = eval V ι (.node (.neg t) [x])
    rw [eval_node]; rfl
  ext _ s d x := by
    show V.ext s d (eval V ι x) = eval V ι (.node (.ext s d) [x])
    rw [eval_node]; rfl
  trunc _ s d x := by
    show V.trunc s d (eval V ι x) = eval V ι (.node (.trunc s d) [x])
    rw [eval_node]; rfl
  ofUInt _ t w n := by
    show V.ofUInt t w n = eval V ι (.node (.ofUInt t w n) [])
    rw [eval_node]; rfl
  ofSInt _ t w n := by
    show V.ofSInt t w n = eval V ι (.node (.ofSInt t w n) [])
    rw [eval_node]; rfl
  call _ p xs := by
    show V.call p (xs.map (eval V ι)) = eval V ι (.node (.call p) xs)
    rw [eval_node]; rfl
  simdSum _ t lanes := by
    show V.simdSum t (lanes.map (Option.map (eval V ι))) =
      eval V ι (.node (.simdSum t (lanes.map Option.isSome)) (lanes.filterMap id))
    rw [eval_node]
    show _ = V.simdSum t (rebuild _ _)
    rw [rebuild_map]
  simdBroadcast _ t lanes k := by
    show V.simdBroadcast t (lanes.map (Option.map (eval V ι))) k =
      eval V ι (.node (.simdBroadcast t k (lanes.map Option.isSome)) (lanes.filterMap id))
    rw [eval_node]
    show _ = V.simdBroadcast t (rebuild _ _) k
    rw [rebuild_map]

/-! ## Observations commute with the map -/

theorem readFloats_map (h : F → G) (mem : Mem F) (r : Nat) (t : FTy) :
    readFloats (Mem.map h mem) r t = (readFloats mem r t).map (Option.map h) := by
  unfold readFloats
  rw [Mem.getElem?_map]
  cases mem[r]? with
  | none => rfl
  | some reg =>
    simp only [Option.map_some, Region.map_cells, Array.size_map, List.map_map]
    apply List.map_congr_left
    intro i _
    simp only [Function.comp_def, Array.getElem?_map]
    cases reg.cells[i * (t.ty.size).getD 1]? with
    | none => rfl
    | some c =>
      cases c with
      | val ty v =>
        cases v <;>
          simp only [Option.map_some, Cell.map_val, Val.map_flt, Val.map_int, Val.map_ptr, Val.map_vec,
            Val.map_poison] <;>
          (try split) <;> rfl
      | _ => rfl

theorem writableBuffers_map (h : F → G) (mem : Mem F) (l : Launch F) :
    writableBuffers (Mem.map h mem) (l.map h) = (writableBuffers mem l).map (List.map (Cell.map h)) := by
  simp only [writableBuffers, Mem.map, Launch.map_regions, Array.size_map, Array.toList_map]
  rw [← List.map_take, List.filter_map, List.map_map]
  simp only [Function.comp_def, Region.map_space, Region.map_cells, Array.toList_map, List.map_map]

/-! ## The equivalence claim and its checker -/

section DecEq
variable [DecidableEq F]

mutual
/-- Equality of values (structural, so the kernel can evaluate it). -/
def Val.decEq : (a b : Val F) → Decidable (a = b)
  | .int w v, .int w' v' =>
    if hw : w = w' then
      if hv : v = v' then isTrue (by rw [hw, hv]) else isFalse (by intro e; injection e with _ e2; exact hv e2)
    else isFalse (by intro e; injection e with e1; exact hw e1)
  | .flt t x, .flt t' x' =>
    if ht : t = t' then
      if hx : x = x' then isTrue (by rw [ht, hx]) else isFalse (by intro e; injection e with _ e2; exact hx e2)
    else isFalse (by intro e; injection e with e1; exact ht e1)
  | .ptr r o, .ptr r' o' =>
    if hr : r = r' then
      if ho : o = o' then isTrue (by rw [hr, ho]) else isFalse (by intro e; injection e with _ e2; exact ho e2)
    else isFalse (by intro e; injection e with e1; exact hr e1)
  | .vec xs, .vec ys =>
    match Val.decEqList xs ys with
    | isTrue e => isTrue (by rw [e])
    | isFalse ne => isFalse (by intro e; injection e with e1; exact ne e1)
  | .poison, .poison => isTrue rfl
  | .int .., .flt .. | .int .., .ptr .. | .int .., .vec .. | .int .., .poison
  | .flt .., .int .. | .flt .., .ptr .. | .flt .., .vec .. | .flt .., .poison
  | .ptr .., .int .. | .ptr .., .flt .. | .ptr .., .vec .. | .ptr .., .poison
  | .vec .., .int .. | .vec .., .flt .. | .vec .., .ptr .. | .vec .., .poison
  | .poison, .int .. | .poison, .flt .. | .poison, .ptr .. | .poison, .vec .. => isFalse (by intro e; cases e)

def Val.decEqList : (xs ys : List (Val F)) → Decidable (xs = ys)
  | [], [] => isTrue rfl
  | [], _ :: _ => isFalse (by intro e; cases e)
  | _ :: _, [] => isFalse (by intro e; cases e)
  | x :: xs, y :: ys =>
    match Val.decEq x y, Val.decEqList xs ys with
    | isTrue h1, isTrue h2 => isTrue (by rw [h1, h2])
    | isFalse h1, _ => isFalse (by intro e; injection e with e1; exact h1 e1)
    | _, isFalse h2 => isFalse (by intro e; injection e with _ e2; exact h2 e2)
end

instance : DecidableEq (Val F) := Val.decEq

end DecEq

deriving instance DecidableEq for Cell

/-- `f` on launch `lf` and `g` on launch `lg` are equivalent for every float semantics: for every
    value model `V` and every assignment `ι` of input values (float inputs are the `FT.input buf idx`
    leaves of the launches, the same `(buf, idx)` naming the same input in both), both runs succeed
    (no undefined behaviour, no error) and every writable (device) buffer of the launches holds the
    same cells afterwards. The output buffer is one of them, so its floats agree; and neither kernel
    writes an input or another buffer differently.

    `check` compares exactly this observation on the free model, and naturality (`run_nat`)
    carries it to every model. -/
def PairEquivClaim (f g : Func) (lf lg : Launch FT) : Prop :=
  ∀ (F : Type) (V : ValueModel F) (ι : Nat → Nat → F),
    ∃ m₁ m₂,
      (run V.toModel f (lf.map (eval V ι))).run = .ok m₁ ∧
      (run V.toModel g (lg.map (eval V ι))).run = .ok m₂ ∧
      writableBuffers m₁ (lf.map (eval V ι)) = writableBuffers m₂ (lg.map (eval V ι))

/-- Both free runs succeed and leave every writable buffer with equal cells (equal terms). -/
def check (f g : Func) (lf lg : Launch FT) : Bool :=
  match runFree f lf, runFree g lg with
  | .ok m₁, .ok m₂ => decide (writableBuffers m₁ lf = writableBuffers m₂ lg)
  | _, _ => false

theorem run_eval (V : ValueModel F) (ι : Nat → Nat → F) (f : Func) (l : Launch FT) {m : Mem FT}
    (hm : runFree f l = .ok m) :
    (run V.toModel f (l.map (eval V ι))).run = .ok (Mem.map (eval V ι) m) := by
  rw [run_nat (eval_hom V ι)]
  unfold runFree at hm
  rw [hm]
  rfl

theorem check_sound (f g : Func) (lf lg : Launch FT) (hc : check f g lf lg = true) :
    PairEquivClaim f g lf lg := by
  intro F V ι
  unfold check at hc
  cases h1 : runFree f lf with
  | error e => simp [h1] at hc
  | ok m₁ =>
    cases h2 : runFree g lg with
    | error e => simp [h1, h2] at hc
    | ok m₂ =>
      simp only [h1, h2, decide_eq_true_eq] at hc
      refine ⟨Mem.map (eval V ι) m₁, Mem.map (eval V ι) m₂, run_eval V ι f _ h1, run_eval V ι g _ h2, ?_⟩
      rw [writableBuffers_map, writableBuffers_map, hc]

end Llvmlean.Equiv
