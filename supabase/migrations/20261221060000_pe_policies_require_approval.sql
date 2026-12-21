-- La publicación administrativa guarda auth.uid() y now() en el mismo UPDATE.
-- El estado publicado se consulta desde varias funciones. Proteger todas en origen.
-- Previo al despliegue guardar respaldo y comprobar que esta consulta devuelve cero.
-- SELECT count(*) FROM private.pe_policies_qa
-- WHERE status = 'published' AND (approved_by IS NULL OR published_at IS NULL);
BEGIN;
SET LOCAL lock_timeout = '3s';
ALTER TABLE private.pe_policies_qa
  ADD CONSTRAINT pe_policies_publication_requires_approval
  CHECK (status <> 'published' OR (approved_by IS NOT NULL AND published_at IS NOT NULL))
  NOT VALID;
ALTER TABLE private.pe_policies_qa
  VALIDATE CONSTRAINT pe_policies_publication_requires_approval;
COMMIT;
-- Reversión sin modificar documentos:
-- ALTER TABLE private.pe_policies_qa DROP CONSTRAINT pe_policies_publication_requires_approval;
