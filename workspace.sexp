(author "luke")
(why "Initialize Ship workspace")

(mount Std)

(open Std.Workspace)

(add
  (fn workspace () (returns Unit) (effects Graph)
    (do
      (let _book
        (app (PackageName "book") (~source (PackageSource.HandWritten (RelDir "apps/book")))))
      (protect (~branch Branch.Any) (~policy BranchPolicy.scratch))
      (protect (~branch (Branch.Exact BranchName.live)) (~policy BranchPolicy.permissive))
      ())))
