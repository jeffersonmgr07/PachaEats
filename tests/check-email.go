package main
import("html/template";"bytes";"fmt";"strings")
func main(){
 t:=template.Must(template.ParseFiles("supabase/templates/confirmation-es.html"))
 for role,want:=range map[string]string{"rider":"repartidores","merchant":"Comercios","customer":"sabores","":"sabores"}{
 var b bytes.Buffer;d:=map[string]any{}
 if role!=""{d["signup_app"]=role}
 if err:=t.Execute(&b,map[string]any{"Data":d,"ConfirmationURL":"https://example.invalid/verify?token=demo&type=signup"});err!=nil{panic(err)}
 if !strings.Contains(b.String(),want)||!strings.Contains(b.String(),"verify?token=demo&amp;type=signup"){panic(role)}
 fmt.Println(role,"OK")
 }}
